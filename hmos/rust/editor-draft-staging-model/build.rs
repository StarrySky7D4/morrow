fn main() {
    let protoc = protoc_bin_vendored::protoc_bin_path().expect("bundled protoc");
    let mut config = prost_build::Config::new();
    config.protoc_executable(protoc);
    config
        .compile_protos(&["schemas/editor_draft_staging.proto"], &["schemas"])
        .expect("original editor draft schema");
    config.extern_path(".morrow.workbench.editor_draft_staging.v1", "crate::proto");
    config
        .compile_protos(&["schemas/editor_draft_import_decision.proto"], &["schemas"])
        .expect("original editor draft import decision schema");
    println!("cargo:rerun-if-changed=schemas/editor_draft_staging.proto");
    println!("cargo:rerun-if-changed=schemas/editor_draft_import_decision.proto");
}
