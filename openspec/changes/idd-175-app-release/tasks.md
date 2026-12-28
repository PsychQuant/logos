## 1. The download

- [x] 1.1 Deliver "One version everywhere"; verification: `ReleaseTests` cover the example "the version of this release"
- [x] 1.2 Deliver "A download holds everything it needs" with one way to assemble the app, for `make bundle` and the release; verification: `ReleaseTests` cover the example "one thing wrong at a time", and `make smoke`
- [x] 1.3 [after: 1.2] Deliver "The signature is that of the release"; verification: `ReleaseTests` cover the examples "changed, soft and curious" and "only for CI"
- [x] 1.4 [after: 1.3] Deliver "One command makes the download", also in CI; verification: `make package-check`, and a run that fails halfway leaves nothing

## 2. Documents

- [x] 2.1 [after: 1.4] Describe the download in `README.md`, `CHANGELOG.md` and `CLAUDE.md`; verification: content review against a package

## 3. The release

- [x] 3.1 [after: 2.1] Make the package with the Developer ID and the notary; verification: a copy marked as downloaded is accepted by macOS and starts on a Mac without the source, with settings of its own and without `cswap`
