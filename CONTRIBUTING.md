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

**Sending it.** Branch from `main` with a name that says what it is: a type, a slash, then a few words, as in `fix/last-table-line`. The type is one of `feat`, `fix`, `docs`, `refactor`, `perf`, `style`, `test`, `build`, `ci`, `chore` or `revert`. Nothing goes straight to `main`. Commits and pull request titles start with the same types. Open a pull request with a title like `fix: keep the last line of a table`, because each one is squashed into a single commit under that title. GitHub looks over every push in a few seconds: nothing private, no networking outside the two files that may, only the colours and text sizes of docs/design.md, and sound scripts. If people will notice the change, add a line to [CHANGELOG.md](CHANGELOG.md) under `Next`.

**The agreement.** The pull request template has a box to tick. It means you accept [CLA.md](CLA.md), which is short: you keep your copyright, your code stays available under the GPL, and the maintainer may also use it under other licences, closed and paid ones included. No such version exists today. It is said here so nobody is surprised later.

**Security problems** go through [SECURITY.md](SECURITY.md), not public issues.

**Two promises to keep.** Text and pictures never leave the Mac, and nothing goes online unless someone presses Check for Updates or downloads the extra reader. A change that breaks either one won't be merged.
