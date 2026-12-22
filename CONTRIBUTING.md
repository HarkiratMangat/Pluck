# Contributing

Bug reports, fixes and ideas are welcome. If you improve Pluck, please send the change back as a pull request so everyone gets it.

**Reporting a misread.** Open an issue with a picture of the text and what Pluck copied. Crop it first: whatever is in the picture becomes public.

**Changing code.**

1. `scripts/make-app.sh` builds `dist/Pluck.app`. The [README](README.md#build) lists what you need.
2. After touching `Sources/PluckCore` or `Models`, run the checks and include the output in your pull request:

   ```bash
   scripts/build.sh PluckBench && .build/out/Products/Release/PluckBench Models/balanced --check
   ```

3. [docs/product.md](docs/product.md) says what Pluck is for and [docs/design.md](docs/design.md) how it looks and speaks.

**The agreement.** The pull request template has a box to tick. It means you accept [CLA.md](CLA.md), which is short: you keep your copyright, your code stays available under the GPL, and the maintainer may also use it under other licences, closed and paid ones included. No such version exists today. It is said here so nobody is surprised later.

**Security problems** go through [SECURITY.md](SECURITY.md), not public issues.

**Two promises to keep.** Text and pictures never leave the Mac, and nothing goes online unless someone presses Check for Updates. A change that breaks either one won't be merged.
