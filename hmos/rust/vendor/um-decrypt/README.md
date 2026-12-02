# Bundled audio decoder

`um_decrypt.wasm` is the unmodified ABI v1 decoder from Morrow's Windows test.58 reference. The Web build ships the same 81,967-byte module. It has no host imports and is included in the HMOS Rust library at build time. [Pinned decoder](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/web/um/um_decrypt.wasm) · [ABI reference](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/web/um/um-decrypt.mjs)

SHA-256 `f737188d0d7accdeac70751927b42ec238c9df4e4e788671114cf787645579da`. The accompanying MIT notice comes from the same revision's decoder package.

The Rust byte checks use copies of the QMC0 and MFLAC input fixtures from that revision. Expected output digests pin the complete corresponding target files. [Reference fixtures](https://github.com/StarrySky7D4/morrow/tree/41a18252914195b0456efc8b74809bdb21ae7eea/test/fixtures/audio)
