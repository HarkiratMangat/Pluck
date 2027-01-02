"""Turns the published PaddleOCR ONNX files into the ones Pluck ships.

    python3 -m venv venv && venv/bin/pip install onnx pyyaml
    venv/bin/python scripts/prepare_models.py <download dir> <out dir> [<taught dir>]

<download dir> holds inference.onnx and inference.yml from huggingface.co/PaddlePaddle, one folder per model:
    small_det, small_rec, tiny_det, tiny_rec           PP-OCRv6_<tier>_{det,rec}_onnx
    script_korean, script_cyrillic, script_greek ...   <language>_PP-OCRv5_mobile_rec_onnx
and two folders from other makers, for the scripts of India and for Hebrew and Georgian:
    indic                                              model.onnx and vocab.json of huggingface.co/sulabhkatiyar/indic-tiny-ocr
    myna                                               woth.onnx and meta_W_woth.json of huggingface.co/greasebird/myna-ocr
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


def merge(model):
    """Training leaves several small convolutions side by side whose results are added up, and then scaled. One does the same."""
    graph = model.graph
    while True:
        weights, producer, uses = {t.name: t for t in graph.initializer}, {o: n for n in graph.node for o in n.output}, {}
        for name in [i for n in graph.node for i in n.input] + [o.name for o in graph.output]:
            uses[name] = uses.get(name, 0) + 1

        def read(name):
            return numpy_helper.to_array(weights[name])

        def kernel(node, like=None):
            """Weight, bias, pads, strides and groups of a convolution, or of the normalisation that stands in for one."""
            if node.op_type == "Conv":
                a = {x.name: helper.get_attribute_value(x) for x in node.attribute}
                w = read(node.input[1])
                b = read(node.input[2]) if len(node.input) > 2 else np.zeros(w.shape[0], np.float32)
                return w, b, list(a.get("pads", [0] * 4)), list(a.get("strides", [1, 1])), a.get("group", 1)
            gamma, beta, mean, var = (read(i) for i in node.input[1:5])
            eps = next((x.f for x in node.attribute if x.name == "epsilon"), 1e-5)
            groups, scale = kernel(like)[4], gamma / np.sqrt(var + eps)
            w = np.zeros((len(gamma), len(gamma) // groups, 1, 1), np.float32)
            w[np.arange(len(gamma)), np.arange(len(gamma)) % w.shape[1], 0, 0] = scale
            return w, (beta - mean * scale).astype(np.float32), [0] * 4, [1, 1], groups

        def join(node):
            sides = [producer.get(i) for i in node.input]
            convs = [n for n in sides if n is not None and n.op_type == "Conv" and n.input[1] in weights and uses[n.output[0]] == 1]
            loose = [read(i) for i in node.input if i in weights and weights[i].data_type == onnx.TensorProto.FLOAT]
            if len(convs) == 1 and len(loose) == 1 and loose[0].size == 1:
                w, b, pads, strides, groups = kernel(convs[0])
                x = float(loose[0].reshape(-1)[0])
                return (convs, w * x, b * x, pads, strides, groups) if node.op_type == "Mul" else (convs, w, b + x, pads, strides, groups)
            if node.op_type != "Add" or not convs or None in sides or any(n.op_type not in ("Conv", "BatchNormalization") or uses[n.output[0]] != 1 for n in sides):
                return None
            if sides[0].input[0] != sides[1].input[0]:
                return None
            one, two = sorted((kernel(n, convs[0]) for n in sides), key=lambda k: -k[0].shape[2] * k[0].shape[3])
            top, left = one[2][0] - two[2][0], one[2][1] - two[2][1]
            below, right = one[0].shape[2] - two[0].shape[2] - top, one[0].shape[3] - two[0].shape[3] - left
            if one[3:] != two[3:] or min(top, left, below, right) < 0:
                return None
            return sides, one[0] + np.pad(two[0], ((0, 0), (0, 0), (top, below), (left, right))), one[1] + two[1], one[2], one[3], one[4]

        found = next(((n, j) for n in graph.node if n.op_type in ("Add", "Mul") and (j := join(n))), None)
        if not found:
            return
        node, (gone, w, b, pads, strides, groups) = found
        name = node.output[0]
        graph.initializer.extend([numpy_helper.from_array(w.astype(np.float32), name + ".kernel"), numpy_helper.from_array(b.astype(np.float32), name + ".bias")])
        place = list(graph.node).index(node)
        graph.node.insert(place, helper.make_node("Conv", [gone[0].input[0], name + ".kernel", name + ".bias"], [name], kernel_shape=w.shape[2:], pads=pads, strides=strides, group=groups))
        for n in [node] + gone:
            graph.node.remove(n)


def plain(model):
    """Newer exports use operations that Pluck's small runtime leaves out. Say the same with older ones."""
    graph, nodes, weights = model.graph, [], {t.name: numpy_helper.to_array(t) for t in model.graph.initializer}

    def number(name, value, kind=np.float32):
        graph.initializer.append(numpy_helper.from_array(np.array(value, kind), name))
        return name

    for node in graph.node:
        a, out = {x.name: helper.get_attribute_value(x) for x in node.attribute}, node.output[0]
        if node.op_type == "HardSwish":
            nodes += [helper.make_node("HardSigmoid", [node.input[0]], [out + ".gate"], alpha=1 / 6, beta=0.5), helper.make_node("Mul", [node.input[0], out + ".gate"], [out])]
        elif node.op_type == "LayerNormalization":
            x, scale, bias = node.input
            assert a.get("axis", -1) == -1
            nodes += [helper.make_node("ReduceMean", [x], [out + ".mean"], axes=[-1], keepdims=1), helper.make_node("Sub", [x, out + ".mean"], [out + ".off"]),
                      helper.make_node("Mul", [out + ".off", out + ".off"], [out + ".square"]), helper.make_node("ReduceMean", [out + ".square"], [out + ".var"], axes=[-1], keepdims=1),
                      helper.make_node("Add", [out + ".var", number(out + ".eps", a.get("epsilon", 1e-5))], [out + ".safe"]), helper.make_node("Sqrt", [out + ".safe"], [out + ".std"]),
                      helper.make_node("Div", [out + ".off", out + ".std"], [out + ".even"]), helper.make_node("Mul", [out + ".even", scale], [out + ".scaled"]),
                      helper.make_node("Add", [out + ".scaled", bias], [out])]
        elif node.op_type == "Gather":
            index, axis = weights[node.input[1]], a.get("axis", 0)
            assert index.ndim == 0
            first = int(index)
            ends = [number(out + ".from", [first], np.int64), number(out + ".to", [first + 1 if first != -1 else 2**31 - 1], np.int64), number(out + ".axis", [axis], np.int64)]
            nodes += [helper.make_node("Slice", [node.input[0], *ends], [out + ".kept"]), helper.make_node("Squeeze", [out + ".kept"], [out], axes=[axis])]
        elif node.op_type in ("Squeeze", "Unsqueeze") and len(node.input) > 1:
            nodes.append(helper.make_node(node.op_type, [node.input[0]], [out], axes=weights[node.input[1]].reshape(-1).tolist()))
        else:
            assert node.op_type != "BatchNormalization", "one is left over"
            kept = [x for x in node.attribute if x.name != "allowzero"]
            del node.attribute[:]
            node.attribute.extend(kept)
            nodes.append(node)
    del graph.node[:]
    graph.node.extend(nodes)
    del model.opset_import[:]
    model.opset_import.append(helper.make_opsetid("", 11))


def rewrite(path, ctc, taught=None, newer=False):
    model = onnx.load(path)
    tidy(model)
    if newer:
        merge(model)
        plain(model)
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
        # MatMul -> Add -> (Identity) -> Softmax at the very end becomes one CTCHead. Some leave the Softmax to the reader.
        def back(name):
            node = producer[name]
            return back(node.input[0]) if node.op_type == "Identity" else node

        softmax = back(graph.output[0].name)
        add = back(softmax.input[0]) if softmax.op_type == "Softmax" else softmax
        assert add.op_type == "Add", (softmax.op_type, add.op_type)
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


def single(path, listed, wanted):
    """Myna reads many lines at once, looks twice at the hard ones, and needs operations Pluck's runtime doesn't have. This is the same
    network for one line, written out by hand, with only the characters in `wanted`. Returns it and its characters."""
    w = {t.name: numpy_helper.to_array(t) for t in onnx.load(path).graph.initializer}
    after = lambda kind: [w[k] for k in sorted((k for k in w if k.startswith(f"onnx::{kind}_")), key=lambda k: int(k.split("_")[1]))]
    scales, local, lines = after("Mul"), after("Conv"), after("MatMul")
    nodes, tensors, known = [], [], {}

    def put(value, kind=np.float32):
        value = np.asarray(value, kind)
        key = value.shape, value.tobytes()
        if key not in known:
            known[key] = f"t{len(tensors)}"
            tensors.append(numpy_helper.from_array(value, known[key]))
        return known[key]

    def do(op, *inputs, domain="", **attributes):
        nodes.append(helper.make_node(op, list(inputs), [f"n{len(nodes)}"], domain=domain, **attributes))
        return nodes[-1].output[0]

    def conv(x, weight, bias=None, strides=(1, 1), keeps=False):
        """With `keeps`, what came in is added to what comes out, which the middle of the kernel can do by itself."""
        weight = (weight if weight.ndim == 4 else weight[:, :, None]).copy()
        high, wide = weight.shape[2:]
        groups = weight.shape[0] if weight.shape[1] == 1 and high * wide > 1 and x != "x" else 1
        if keeps:
            weight[:, 0, high // 2, wide // 2] += 1
        return do("Conv", x, put(weight), put(np.zeros(len(weight)) if bias is None else bias),
                  kernel_shape=[high, wide], pads=[high // 2, wide // 2] * 2, strides=strides, group=groups)

    ints = lambda *values: put(values, np.int64)
    linear = lambda x, weight, bias: do("Add", do("MatMul", x, put(weight)), put(bias))

    def even(x, name):
        off = do("Sub", x, do("ReduceMean", x, axes=[-1], keepdims=1))
        size = do("Sqrt", do("Add", do("ReduceMean", do("Mul", off, off), axes=[-1], keepdims=1), put(1e-5)))
        return do("Add", do("Mul", do("Div", off, size), put(w[name + ".weight"])), put(w[name + ".bias"]))

    take = iter(scales)
    drawn = lambda x, name, **more: conv(x, w[name] * next(take)[:, None], **more)
    relu = lambda x: do("Relu", x)
    x = relu(drawn("x", "stem.0.weight", strides=(2, 2)))
    x = relu(drawn(drawn(x, "stem.2.weight", strides=(1, 2)), "stem.4.weight"))

    def block(x, name):
        x = drawn(x, name + ".dw.0.weight", keeps=True)
        return do("Add", x, drawn(relu(drawn(x, name + ".ffn.0.weight")), name + ".ffn.2.weight"))

    x = block(x, "s1.0")
    x = block(relu(drawn(drawn(x, "s2.0.m.0.weight", strides=(2, 1)), "s2.0.m.2.weight")), "s2.1")
    x = block(block(relu(drawn(drawn(x, "s3.0.m.0.weight", strides=(2, 1)), "s3.0.m.2.weight")), "s3.1"), "s3.2")
    x = do("MaxPool", x, kernel_shape=[6, 1], strides=[1, 1])
    for i in range(6):
        a, ab, b, bb, c, cb = local[i * 6:i * 6 + 6]
        x = conv(x, a, ab, keeps=True)
        more = conv(relu(conv(x, b, bb)), c, cb)
        if i == 5:
            gate = relu(conv(do("GlobalAveragePool", more), w["local.5.se.f1.weight"], w["local.5.se.f1.bias"]))
            more = do("Mul", more, do("Sigmoid", conv(gate, w["local.5.se.f2.weight"], w["local.5.se.f2.bias"])))
        x = do("Add", x, more)

    # Each step looks at the 128 around it, a window at a time. The last window is filled up with nothing.
    part = lambda x, a, b, axis: do("Slice", x, ints(a), ints(b), ints(axis))
    end = 2**31 - 1
    count = part(do("Shape", x), 3, 4, 0)
    window = do("Cast", do("Clip", do("Cast", count, to=1), put(1.0), put(128.0)), to=7)
    windows = do("Div", do("Sub", do("Add", count, window), ints(1)), window)
    spare = do("Sub", do("Mul", windows, window), count)
    nothing = onnx.numpy_helper.from_array(np.zeros(1, np.float32))
    fill = do("ConstantOfShape", do("Concat", ints(1), spare, ints(128), axis=0), value=nothing)
    empty = do("ConstantOfShape", do("Concat", ints(1), spare, ints(1), axis=0), value=nothing)
    one = do("ConstantOfShape", do("Concat", ints(1), count, ints(1), axis=0), value=onnx.numpy_helper.from_array(np.ones(1, np.float32)))
    real = do("Concat", one, empty, axis=1)
    flat = lambda x: do("Reshape", x, ints(1, 128, -1))
    x = do("Concat", do("Transpose", flat(x), perm=[0, 2, 1]), fill, axis=1)

    roll = lambda x, by: do("Concat", part(x, by, end, 1), part(x, 0, by, 1), axis=1)
    heads = do("Concat", windows, window, ints(4, 32), axis=0)
    unseen = lambda shifted: do("Mul", do("Sub", do("Reshape", roll(real, 64) if shifted else real, do("Concat", windows, ints(1, 1), window, axis=0)), put(1.0)), put(1e4))
    hidden = [unseen(False), unseen(True)]

    def look(x, i):
        name = f"glob.{i}"
        qkv, proj, up, down = lines[i * 4:i * 4 + 4]
        x = do("Reshape", do("Transpose", do("Mul", x, real), perm=[0, 2, 1]), ints(1, 128, 1, -1))
        x = do("Transpose", flat(conv(x, w[name + ".pe.weight"], w[name + ".pe.bias"], keeps=True)), perm=[0, 2, 1])
        seen = even(x, name + ".n1")
        seen = roll(seen, 64) if i else seen
        q, k, v = (do("Reshape", linear(seen, qkv[:, j * 128:j * 128 + 128], w[name + ".qkv.bias"][j * 128:j * 128 + 128]), heads) for j in range(3))
        q, k, v = do("Transpose", q, perm=[0, 2, 1, 3]), do("Transpose", k, perm=[0, 2, 3, 1]), do("Transpose", v, perm=[0, 2, 1, 3])
        share = do("Softmax", do("Add", do("Mul", do("MatMul", q, k), put(32**-0.5)), hidden[i]), axis=3)
        seen = do("Reshape", do("Transpose", do("MatMul", share, v), perm=[0, 2, 1, 3]), ints(1, -1, 128))
        seen = linear(seen, proj, w[name + ".proj.bias"])
        x = do("Add", x, roll(seen, -64) if i else seen)
        return do("Add", x, linear(relu(linear(even(x, name + ".n2"), up, w[name + ".ffn.0.bias"])), down, w[name + ".ffn.2.bias"]))

    x = look(look(x, 0), 1)
    x = look(look(do("Add", x, put(w["pass_emb"])), 0), 1)
    x = even(do("Slice", x, ints(0), count, ints(1)), "head.norm")

    # A character is the direction its step points in. Some are made of parts: a base, a form and a mark.
    code = w["hp_code"]
    points = np.concatenate([w["hp_free"], w["hp_S"][code // 360] + w["hp_A"][code // 60 % 6] + w["hp_B"][code % 60]])
    points /= np.linalg.norm(points, axis=1, keepdims=True)
    kept = [i for i, c in enumerate(listed) if wanted(c)]
    way = do("Reshape", linear(x, lines[9], w["head.to_q.bias"]), ints(1, -1, 48))
    way = do("Div", way, do("Sqrt", do("Add", do("Mul", do("ReduceMean", do("Mul", way, way), axes=[-1], keepdims=1), put(48.0)), put(1e-12))))
    scale = np.exp(w["head.log_scale"])
    best = do("CTCHead", way, put(points[kept].T * scale), put(w["head.bias"][kept]), domain="pluck")
    blank = do("Sigmoid", do("Reshape", linear(x, lines[8], w["head.to_blank.bias"]), ints(1, -1, 1)))
    sure = do("Mul", part(best, 1, 2, 2), do("Sub", put(1.0), blank))
    there = do("Clip", do("Mul", do("Sub", sure, blank), put(1e9)), put(0.0), put(1.0))
    nodes.append(helper.make_node("Concat", [do("Mul", do("Add", part(best, 0, 1, 2), put(1.0)), there), sure], ["best"], axis=2))
    graph = helper.make_graph(nodes, "line", [helper.make_tensor_value_info("x", 1, [1, 1, 48, None])], [helper.make_tensor_value_info("best", 1, [None, None, 2])], tensors)
    return helper.make_model(graph, opset_imports=[helper.make_opsetid("", 11), helper.make_opsetid("pluck", 1)], ir_version=6), [listed[i] for i in kept]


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

if (source / "indic").exists():
    out = target / "scripts" / "indic"
    out.mkdir(parents=True, exist_ok=True)
    model, converted = rewrite(source / "indic" / "model.onnx", True, newer=True)
    save(model, out / "rec.onnx")
    # Its list holds the numbers of the characters, after the blank.
    (out / "dict.txt").write_text("\n".join(map(chr, json.loads((source / "indic" / "vocab.json").read_text())[1:])), encoding="utf-8")
    print(f"indic: {converted} convolutions moved to Accelerate")

if (source / "myna").exists():
    out = target / "scripts" / "myna"
    out.mkdir(parents=True, exist_ok=True)
    notes = json.loads((source / "myna" / "meta_W_woth.json").read_text(encoding="utf-8"))["vocab"]
    # It knows Arabic, Armenian and Ethiopic too, but is only asked for Hebrew and Georgian. One network less to get wrong.
    extra = "–—…„“”‘’«»•·№°×₪€£§©®™−≤≥½"
    own = lambda c: c.isascii() or c in extra or any(a <= ord(c[0]) <= b for a, b in ((0x590, 0x5FF), (0xFB1D, 0xFB4F), (0x10A0, 0x10FF), (0x1C90, 0x1CBF)))
    model, listed = single(source / "myna" / "woth.onnx", (notes if isinstance(notes, dict) else json.loads(notes))["chars"], own)
    save(model, out / "rec.onnx")
    (out / "dict.txt").write_text("\n".join(listed), encoding="utf-8")
    print(f"myna: {len(listed)} characters")
