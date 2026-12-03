fn main() {
    let protoc = protoc_bin_vendored::protoc_bin_path().expect("bundled protoc");
    let mut config = prost_build::Config::new();
    config.protoc_executable(&protoc);
    config
        .compile_protos(
            &["schemas/editor_draft.proto", "schemas/editor_intent.proto"],
            &["schemas"],
        )
        .expect("original editor draft schema");
    println!("cargo:rerun-if-changed=schemas/editor_draft.proto");
    println!("cargo:rerun-if-changed=schemas/editor_intent.proto");

    let windows =
        std::path::PathBuf::from(std::env::var_os("OUT_DIR").expect("OUT_DIR")).join("windows");
    std::fs::create_dir_all(&windows).expect("Windows draft schema output");
    prost_build::Config::new()
        .protoc_executable(protoc)
        .out_dir(windows)
        .compile_protos(
            &["schemas/windows/editor_draft.proto"],
            &["schemas/windows"],
        )
        .expect("original Windows draft schema");
    println!("cargo:rerun-if-changed=schemas/windows/editor_draft.proto");
}
