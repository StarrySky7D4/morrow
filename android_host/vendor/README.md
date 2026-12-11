# Android JNI dependency

`jni/` contains the build sources for crates.io `jni` 0.22.4 from upstream commit
`5ae9458a4ec44c5318f37ddc7569c1d4ae8a69e7`. The MIT and Apache 2.0 license files
come from the same upstream revision.

The Android workspace patches this crate in `jni/src/macros.rs`. Android's JNI
header declares `jboolean` as an unsigned byte. On the API 36 ARM64 translation
layer, JNI boolean results can carry unspecified bits above that byte. The
workaround reads the byte before converting it to a Rust boolean on Android
AArch64. Other targets keep the upstream call path.
