## 1. The hosted CI

- [x] 1.1 Keep the changed "A download holds everything it needs" true; verification: `ReleaseTests` cover the examples "one thing wrong at a time" and "the list of files of the shaders"
- [x] 1.2 Let the CI job of the download find the Metal toolchain; verification: the job passes
- [x] 1.3 Make the test of endless output independent of the speed of the Mac; verification: `CswapProcessTests`
