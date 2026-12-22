# Teaching the reading model

PP-OCRv6 has entries for ⌘ and ⌥ but rarely uses them, and has none for most Vietnamese letters. The layers below the last one do tell them apart, so only the last layer needs teaching. The published weights for every other letter stay as they are.

Adding a character is not free. Each one is a new way to misread the ones that look like it: teaching 247 decorative symbols at once turned © into ꩜ and l into Ⅱ. Keep the list short, and run `--check` and a page of ordinary text before and after.

The same features also say which script a line is in, which is how Pluck chooses a model without being told.

```bash
python3 -m venv venv && venv/bin/pip install numpy onnx onnxruntime torch rapidfuzz
venv/bin/python scripts/teach/corpus.py                                   # corpus/
venv/bin/python scripts/teach/lines.py 12000 1 lines.json Sources         # what to draw
.build/out/Products/Release/PluckBench Models/balanced --crops lines.json crops
venv/bin/python scripts/teach/features.py small_rec/inference.onnx crops small
venv/bin/python scripts/teach/train.py small crops <published dict.txt>
```

Rename `small-new.npz` and `small-new.json` to `small.npz` and `small.json`, do the same for `tiny`, and pass their folder to `scripts/prepare_models.py`.
