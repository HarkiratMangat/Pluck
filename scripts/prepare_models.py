"""Turns the published PaddleOCR ONNX files into the ones Pluck ships.

    python3 -m venv venv && venv/bin/pip install onnx pyyaml
    venv/bin/python scripts/prepare_models.py <download dir> <out dir> [<taught dir>]

<download dir> holds inference.onnx and inference.yml from huggingface.co/PaddlePaddle, one folder per model:
    small_det, small_rec, tiny_det, tiny_rec           PP-OCRv6_<tier>_{det,rec}_onnx
    script_korean, script_cyrillic, script_greek ...   <language>_PP-OCRv5_mobile_rec_onnx
<taught dir> holds what scripts/teach makes, small.npz and small.json, tiny.npz and tiny.json. The shipped ones are in scripts/teach.
"""
import json
import pathlib
import sys

import numpy as np
import onnx
import yaml
from onnx import helper, numpy_helper


def tidy(model):
    """Older exports keep their weights in Constant nodes behind Identities. Make them plain initializers."""
    graph, kept, alias = model.graph, [], {}
    for node in graph.node:
        if node.op_type == "Constant" and node.attribute[0].name == "value":
            tensor = node.attribute[0].t
            tensor.name = node.output[0]
            graph.initializer.append(tensor)
        else:
            kept.append(node)
    names, outputs, final = {t.name for t in graph.initializer}, {o.name for o in graph.output}, []
    for node in kept:
        source = alias.get(node.input[0], node.input[0]) if node.input else None
        if node.op_type == "Identity" and source in names and node.output[0] not in outputs:
            alias[node.output[0]] = source
        else:
            final.append(node)
    for node in final:
        for i, name in enumerate(node.input):
            node.input[i] = alias.get(name, name)
    del graph.node[:]
    graph.node.extend(final)


def halve(model):
    """Store weights as 16-bit numbers and widen them while loading. Half the size, same readings."""
    graph, casts = model.graph, []
    for tensor in list(graph.initializer):
        values = numpy_helper.to_array(tensor)
        if values.dtype != np.float32 or values.size < 256 or np.abs(values).max() > 6e4:
            continue
        name = tensor.name
        graph.initializer.remove(tensor)
        graph.initializer.append(numpy_helper.from_array(values.astype(np.float16), name + ".half"))
        casts.append(helper.make_node("Cast", [name + ".half"], [name], to=onnx.TensorProto.FLOAT))
    nodes = casts + list(graph.node)
    del graph.node[:]
    graph.node.extend(nodes)


def rewrite(path, ctc, taught=None):
    model = onnx.load(path)
    tidy(model)
    graph = model.graph
    weights = {t.name: t for t in graph.initializer}
    users = {}
    for node in graph.node:
        for name in node.input:
            users.setdefault(name, []).append(node)
    producer = {name: node for node in graph.node for name in node.output}
    converted = 0

    for node in graph.node:
        if node.op_type != "Conv" or node.input[1] not in weights:
            continue
        attributes = {a.name: helper.get_attribute_value(a) for a in node.attribute}
        weight = numpy_helper.to_array(weights[node.input[1]])
        if weight.shape[2:] != (1, 1) or attributes.get("group", 1) != 1:
            continue
        if any(s != 1 for s in attributes.get("strides", [1])) or any(attributes.get("pads", [0])):
            continue
        name = node.output[0] + ".w"
        graph.initializer.append(numpy_helper.from_array(weight[:, :, 0, 0].copy(), name))
        bias = node.input[2] if len(node.input) > 2 else None
        if not bias:
            bias = name + ".b"
            graph.initializer.append(numpy_helper.from_array(np.zeros(weight.shape[0], np.float32), bias))
        inputs = [node.input[0], name, bias]
        node.op_type, node.domain = "Pointwise", "pluck"
        del node.attribute[:]
        del node.input[:]
        node.input.extend(inputs)
        converted += 1

    if ctc:
        # MatMul -> Add -> (Identity) -> Softmax at the very end becomes one CTCHead.
        def back(name):
            node = producer[name]
            return back(node.input[0]) if node.op_type == "Identity" else node

        softmax = back(graph.output[0].name)
        add = back(softmax.input[0])
        assert softmax.op_type == "Softmax" and add.op_type == "Add", (softmax.op_type, add.op_type)
        bias = next(i for i in add.input if i in weights or producer.get(i) is None or producer[i].op_type == "Identity")
        matmul = back(next(i for i in add.input if i != bias))
        assert matmul.op_type == "MatMul"

        def constant(name):
            while name not in weights:
                name = producer[name].input[0]
            return name

        features, names = matmul.input[0], [constant(matmul.input[1]), constant(bias)]
        if taught:
            # The last layer as taught by scripts/teach: some letters and symbols are better, some are new.
            names = ["taught.w", "taught.b"]
            graph.initializer.extend([numpy_helper.from_array(taught["W"], names[0]), numpy_helper.from_array(taught["b"], names[1])])
        head = helper.make_node("CTCHead", [features, *names], ["steps" if taught else "best"], domain="pluck")
        graph.node.append(head)
        if taught:
            # After the last step come rows of (0, probability), one per script the line may be in.
            count = taught["SW"].shape[1]
            graph.initializer.extend([numpy_helper.from_array(taught["SW"], "script.w"), numpy_helper.from_array(taught["Sb"], "script.b"),
                                      numpy_helper.from_array(np.zeros((1, count, 1), np.float32), "script.zero"),
                                      numpy_helper.from_array(np.array([1, count, 1], np.int64), "script.shape")])
            graph.node.extend([
                helper.make_node("ReduceMean", [features], ["script.mean"], axes=[1], keepdims=0),
                helper.make_node("Gemm", ["script.mean", "script.w", "script.b"], ["script.score"]),
                helper.make_node("Softmax", ["script.score"], ["script.p"], axis=1),
                helper.make_node("Reshape", ["script.p", "script.shape"], ["script.column"]),
                helper.make_node("Concat", ["script.zero", "script.column"], ["script.rows"], axis=2),
                helper.make_node("Concat", ["steps", "script.rows"], ["best"], axis=1),
            ])
        del graph.output[:]
        graph.output.append(helper.make_tensor_value_info("best", onnx.TensorProto.FLOAT, [None, None, 2]))

    # Drop whatever no longer feeds the output.
    needed, kept = {o.name for o in graph.output}, []
    for node in reversed(graph.node):
        if any(o in needed for o in node.output):
            kept.append(node)
            needed.update(node.input)
    del graph.node[:]
    graph.node.extend(reversed(kept))
    initializers = [t for t in graph.initializer if t.name in needed]
    del graph.initializer[:]
    graph.initializer.extend(initializers)
    del graph.value_info[:]
    model.opset_import.append(helper.make_opsetid("pluck", 1))
    return model, converted


source, target = map(pathlib.Path, sys.argv[1:3])
teaching = pathlib.Path(sys.argv[3]) if len(sys.argv) > 3 else None


def characters(folder):
    config = yaml.safe_load((folder / "inference.yml").read_text())
    return list(map(str, config["PostProcess"]["character_dict"]))


def save(model, path):
    halve(model)
    onnx.save(model, path)


for tier, name in {"small": "balanced", "tiny": "fast"}.items():
    out = target / name
    out.mkdir(parents=True, exist_ok=True)
    listed, taught = characters(source / f"{tier}_rec"), None
    if teaching and (teaching / f"{tier}.npz").exists():
        taught, notes = {k: v.astype(np.float32) for k, v in np.load(teaching / f"{tier}.npz").items()}, json.loads((teaching / f"{tier}.json").read_text())
        listed += [" "] + notes["new"]
        (out / "scripts.txt").write_text("\n".join(notes["kinds"]))
    for kind in ("det", "rec"):
        model, converted = rewrite(source / f"{tier}_{kind}" / "inference.onnx", kind == "rec", taught if kind == "rec" else None)
        save(model, out / f"{kind}.onnx")
        print(f"{name} {kind}: {converted} convolutions moved to Accelerate")
    (out / "dict.txt").write_text("\n".join(listed))

for folder in sorted(source.glob("script_*")):
    out = target / "scripts" / folder.name.removeprefix("script_")
    out.mkdir(parents=True, exist_ok=True)
    model, converted = rewrite(folder / "inference.onnx", True)
    save(model, out / "rec.onnx")
    (out / "dict.txt").write_text("\n".join(characters(folder)))
    print(f"{out.name}: {converted} convolutions moved to Accelerate")
