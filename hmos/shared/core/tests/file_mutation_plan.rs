#![cfg(not(target_arch = "wasm32"))]

use morrow_core::{
    Error,
    file_mutation::{Disposition, MutationRequest, RequestRecord, Target},
    file_path::RelativeFilePath,
    io_evidence::{Kind, Material},
    io_intent::{Phase, Record},
    store::Store,
};
use sha2::{Digest, Sha256};

const SUBJECT: &str = "morrow.file-actions.v1";

fn original(operation: &str) -> (Record, Material) {
    let request = RequestRecord::new(MutationRequest {
        operation_id: operation.into(),
        subject: SUBJECT.into(),
        package_sha256: [1; 32],
        approval_sha256: [2; 32],
        target: Target {
            reference: [3; 32],
            relative_path: Some(RelativeFilePath::parse("验证.txt").unwrap()),
        },
        disposition: Disposition::Create,
        expected_identity: None,
        content_length: 0,
        content_sha256: Some(Sha256::digest([]).into()),
    })
    .unwrap();
    let command = request.command().unwrap();
    let material = Material::encode(
        Kind::Request,
        &command.operation_id,
        &command.subject,
        command.request_sha256,
        request.container(),
    )
    .unwrap();
    (Record::prepared(command).unwrap(), material)
}

#[test]
fn prepared_original_is_durable_and_generic_dispatch_is_unavailable() {
    let scratch = tempfile::tempdir().unwrap();
    let path = scratch.path().join("plans.sqlite");
    let mut store = Store::open(&path, Default::default()).unwrap();
    let (prepared, material) = original("create-plan");
    assert!(
        store
            .append_io_intent_local_authorized(&prepared, || Ok(()))
            .is_err()
    );

    for _ in 0..2 {
        let saved = store
            .prepare_file_mutation_local_authorized(&prepared, &material, || Ok(()))
            .unwrap();
        assert_eq!(saved.raw(), prepared.raw());
    }
    assert_eq!(store.io_intent_reservation_usage().unwrap().0, 1);
    assert_eq!(store.io_material_reservation_usage().unwrap().0, 1);
    drop(store);

    let mut store = Store::open_existing(&path, Default::default()).unwrap();
    let saved = store
        .lookup_io_intent(SUBJECT, "create-plan")
        .unwrap()
        .unwrap();
    assert_eq!(saved.raw(), prepared.raw());
    let input = store
        .io_material(SUBJECT, "create-plan", Kind::Request)
        .unwrap()
        .unwrap();
    assert_eq!(input.payload(), material.payload());
    assert!(
        store
            .io_material("unrelated", "create-plan", Kind::Request)
            .unwrap()
            .is_none()
    );

    let claim = saved.propose_dispatch_boundary().unwrap();
    assert!(
        store
            .claim_io_dispatch_local_authorized(&claim, || Ok(()))
            .is_err()
    );
    assert!(
        store
            .append_io_intent_local_authorized(&claim, || Ok(()))
            .is_err()
    );
    let cancelled = saved.propose_cancel_before_dispatch().unwrap();
    let closed = store
        .append_io_intent_local_authorized(&cancelled, || Ok(()))
        .unwrap();
    assert_eq!(closed.phase(), Phase::CancelledBeforeDispatch);
    assert_eq!(store.io_intent_reservation_usage().unwrap(), (0, 0));
    assert_eq!(store.io_material_reservation_usage().unwrap(), (0, 0));
    assert!(
        store
            .prepare_file_mutation_local_authorized(&prepared, &material, || Ok(()))
            .is_err()
    );
    drop(store);

    let store = Store::open_existing(&path, Default::default()).unwrap();
    assert_eq!(
        store
            .lookup_io_intent(SUBJECT, "create-plan")
            .unwrap()
            .unwrap()
            .raw(),
        cancelled.raw()
    );
    assert_eq!(
        store
            .io_material(SUBJECT, "create-plan", Kind::Request)
            .unwrap()
            .unwrap()
            .payload(),
        material.payload()
    );
}

#[test]
fn late_revocation_rolls_back_the_plan_original_and_capacity_together() {
    let scratch = tempfile::tempdir().unwrap();
    let mut store = Store::open(&scratch.path().join("plans.sqlite"), Default::default()).unwrap();
    let (control, input) = original("control");
    let mut checks = 0;
    store
        .prepare_file_mutation_local_authorized(&control, &input, || {
            checks += 1;
            Ok(())
        })
        .unwrap();
    assert!(checks > 1);
    let followup = store.io_intent_reservation_usage().unwrap();
    let materials = store.io_material_reservation_usage().unwrap();

    let (denied, input) = original("denied");
    let mut remaining = checks;
    let error = store
        .prepare_file_mutation_local_authorized(&denied, &input, || {
            remaining -= 1;
            if remaining == 0 {
                return Err(Error::Invalid("approval revoked"));
            }
            Ok(())
        })
        .unwrap_err();
    assert_eq!(error, Error::Invalid("approval revoked"));
    assert!(store.lookup_io_intent(SUBJECT, "denied").unwrap().is_none());
    assert!(
        store
            .io_material(SUBJECT, "denied", Kind::Request)
            .unwrap()
            .is_none()
    );
    assert_eq!(store.io_intent_reservation_usage().unwrap(), followup);
    assert_eq!(store.io_material_reservation_usage().unwrap(), materials);
}
