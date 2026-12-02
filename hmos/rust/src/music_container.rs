use std::{
    io::{Read, Write},
    sync::{Mutex, OnceLock},
};

use wasmi::{Config, Engine, Linker, Module, Store, StoreLimitsBuilder};

use crate::{
    Result,
    file_stream::{FileMetadata, MAX_MUSIC_IMPORT_BYTES, prepare_music},
};

const DECODER: &[u8] = include_bytes!("../vendor/um-decrypt/um_decrypt.wasm");
const ABI_VERSION: u32 = 1;
const INFO_BYTES: u32 = 24;
const MEMORY_OVERHEAD: usize = 8 * 1024 * 1024;
const FUEL_PER_BYTE: u64 = 256;
const INITIAL_FUEL: u64 = 12_000_000;
static MODULE: OnceLock<Result<Module>> = OnceLock::new();
static DECODE: Mutex<()> = Mutex::new(());

fn runtime_error(error: wasmi::Error) -> String {
    if error.as_trap_code() == Some(wasmi::TrapCode::OutOfFuel) {
        "MusicContainerLimit".into()
    } else {
        "MusicDecoderUnavailable".into()
    }
}

fn module() -> Result<&'static Module> {
    MODULE.get_or_init(|| {
        let mut config = Config::default();
        config.consume_fuel(true);
        let module = Module::new(&Engine::new(&config), DECODER).map_err(runtime_error)?;
        if module.imports().next().is_some() {
            return Err("MusicDecoderUnavailable".into());
        }
        Ok(module)
    }).as_ref().map_err(Clone::clone)
}

fn check_status(status: u32) -> Result<()> {
    Err(match status {
        0 => return Ok(()),
        4 | 5 => "MusicContainerUnsupported",
        6 => "MusicContainerKeyRequired",
        10 => "MusicContainerLimit",
        255 => "MusicDecoderUnavailable",
        _ => "MusicContainerInvalid",
    }.into())
}

fn extension(format: u32) -> Result<&'static str> {
    Ok(match format {
        1 => "mp3",
        2 => "flac",
        3 => "ogg",
        4 => "m4a",
        5 => "wav",
        6 => "wma",
        7 => "dff",
        8 => "aac",
        9 => "ape",
        _ => return Err("MusicContainerUnsupported".into()),
    })
}

pub(crate) fn prepare_container(
    reader: &mut impl Read,
    writer: &mut impl Write,
    source_length: u64,
    limit: u64,
    format: u32,
) -> Result<(FileMetadata, &'static str)> {
    if source_length == 0 || source_length > limit || limit > MAX_MUSIC_IMPORT_BYTES {
        return Err("MusicContainerLimit".into());
    }
    if format > 7 {
        return Err("MusicContainerUnsupported".into());
    }
    let _permit = DECODE.lock().map_err(|_| "MusicDecoderUnavailable")?;
    let module = module()?;
    let engine = module.engine();
    let limits = StoreLimitsBuilder::new()
        .memory_size(source_length as usize + MEMORY_OVERHEAD)
        .memories(1)
        .tables(1)
        .table_elements(1024)
        .instances(1)
        .build();
    // Each capture owns its memory and decoder handles, including on a trap.
    let mut store = Store::new(engine, limits);
    store.limiter(|limits| limits);
    store.set_fuel(INITIAL_FUEL + FUEL_PER_BYTE * source_length).map_err(runtime_error)?;
    let decoder = Linker::new(engine).instantiate_and_start(&mut store, module).map_err(runtime_error)?;
    let memory = decoder.get_memory(&store, "memory").ok_or("MusicDecoderUnavailable")?;
    let abi = decoder.get_typed_func::<(), u32>(&store, "um_abi_version").map_err(runtime_error)?;
    if abi.call(&mut store, ()).map_err(runtime_error)? != ABI_VERSION {
        return Err("MusicDecoderUnavailable".into());
    }
    let alloc = decoder.get_typed_func::<u32, u32>(&store, "um_buffer_alloc").map_err(runtime_error)?;
    let input_ptr = alloc.call(&mut store, source_length as u32).map_err(runtime_error)?;
    let info_ptr = alloc.call(&mut store, INFO_BYTES).map_err(runtime_error)?;
    if input_ptr == 0 || info_ptr == 0 {
        return Err("MusicContainerLimit".into());
    }
    // Read directly into guest memory. Decoding in place keeps a single copy
    // of the audio in memory, and only fully decoded bytes reach the spool.
    let start = input_ptr as usize;
    let input = memory.data_mut(&mut store)
        .get_mut(start..start + source_length as usize)
        .ok_or("MusicDecoderUnavailable")?;
    reader.read_exact(input).map_err(|_| "MusicContainerReadChanged")?;
    if reader.read(&mut [0]).map_err(|_| "MusicContainerReadChanged")? != 0 {
        return Err("MusicContainerReadChanged".into());
    }
    let open = decoder.get_typed_func::<(u32, u32, u32, u32, u32, u32, u32), u32>(
        &store, "um_decoder_new",
    ).map_err(runtime_error)?;
    check_status(open.call(&mut store, (input_ptr, source_length as u32, format, 0, 0, 0, info_ptr))
        .map_err(runtime_error)?)?;

    let mut info = [0_u8; INFO_BYTES as usize];
    memory.read(&store, info_ptr as usize, &mut info[..8]).map_err(|_| "MusicDecoderUnavailable")?;
    let handle = u64::from_le_bytes(info[..8].try_into().expect("ABI handle is eight bytes"));
    let describe = decoder.get_typed_func::<(u64, u32), u32>(&store, "um_decoder_info").map_err(runtime_error)?;
    check_status(describe.call(&mut store, (handle, info_ptr)).map_err(runtime_error)?)?;
    memory.read(&store, info_ptr as usize, &mut info).map_err(|_| "MusicDecoderUnavailable")?;
    let offset = u64::from_le_bytes(info[..8].try_into().expect("ABI offset is eight bytes"));
    let length = u64::from_le_bytes(info[8..16].try_into().expect("ABI length is eight bytes"));
    if length == 0 || offset > source_length || length > source_length - offset {
        return Err("MusicContainerInvalid".into());
    }
    let output_extension = extension(u32::from_le_bytes(info[20..24].try_into().expect("ABI format is four bytes")))?;
    let audio_ptr = input_ptr.checked_add(offset as u32).ok_or("MusicContainerInvalid")?;
    let decrypt = decoder.get_typed_func::<(u64, u64, u32, u32), u32>(&store, "um_decoder_decrypt")
        .map_err(runtime_error)?;
    check_status(decrypt.call(&mut store, (handle, 0, audio_ptr, length as u32)).map_err(runtime_error)?)?;
    let first = audio_ptr as usize;
    let mut audio = memory.data(&store).get(first..first + length as usize).ok_or("MusicDecoderUnavailable")?;
    Ok((prepare_music(&mut audio, writer, limit)?, output_extension))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn qmc_variants_match_the_windows_reference_bytes() {
        let mflac = [
            include_bytes!("../tests/fixtures/music/mflac_map_raw.bin").as_slice(),
            include_bytes!("../tests/fixtures/music/mflac_map_suffix.bin").as_slice(),
        ].concat();
        let qmc0 = include_bytes!("../tests/fixtures/music/qmc0_static_raw.bin");
        for (input, expected_extension, expected_digest) in [
            (qmc0.as_slice(), "mp3", "4b5b9c78ec2f88e7c4354a2cda412faa19f26869293249ab4a97e00f773337fb"),
            (mflac.as_slice(), "flac", "c12855eefde592bfef686e6ae9604f4310078a1fdd60ab8dd31594fa514c8e06"),
        ] {
            let mut output = Vec::new();
            let (file, extension) = prepare_container(&mut &input[..], &mut output, input.len() as u64, MAX_MUSIC_IMPORT_BYTES, 2).unwrap();
            assert_eq!(extension, expected_extension);
            assert_eq!(file.byte_length, "65536");
            assert_eq!(file.sha256, expected_digest);
        }
    }

    #[test]
    fn kwm_decodes_the_wav_payload_after_its_header() {
        let mut wav = vec![0; 16_044];
        wav[..44].copy_from_slice(b"RIFF\xa4\x3e\0\0WAVEfmt \x10\0\0\0\x01\0\x01\0\x40\x1f\0\0\x80\x3e\0\0\x02\0\x10\0data\x80\x3e\0\0");
        let mut kwm = vec![0; 1024];
        kwm[..16].copy_from_slice(b"yeelion-kuwo-tme");
        kwm[24..32].copy_from_slice(&12_345_u64.to_le_bytes());
        let mask = b"MoOtOiTvINGwd2E6n0E1i7L5t2IoOoNk";
        kwm.extend(wav.iter().enumerate().map(|(index, byte)| {
            let key_index = index % mask.len();
            byte ^ mask[key_index] ^ b"12345"[key_index % 5]
        }));
        let mut output = Vec::new();
        let (file, extension) = prepare_container(&mut kwm.as_slice(), &mut output, kwm.len() as u64, MAX_MUSIC_IMPORT_BYTES, 4).unwrap();
        assert_eq!(extension, "wav");
        assert_eq!(output, wav);
        assert_eq!(file.byte_length, "16044");
    }

    #[test]
    fn malformed_key_required_and_changed_sources_write_no_audio() {
        let mut kgg = [0_u8; 140];
        kgg[..16].copy_from_slice(&[
            0x7c, 0xd5, 0x32, 0xeb, 0x86, 0x02, 0x7f, 0x4b, 0xa8, 0xaf, 0xa6, 0x8e, 0x0f, 0xff, 0x99, 0x14,
        ]);
        kgg[16..20].copy_from_slice(&128_u32.to_le_bytes());
        kgg[20..24].copy_from_slice(&5_u32.to_le_bytes());
        kgg[68..72].copy_from_slice(&32_u32.to_le_bytes());
        kgg[72..104].copy_from_slice(b"0123456789abcdef0123456789abcdef");
        for (input, length, limit, format, error) in [
            (b"bad".as_slice(), 3, 64, 1, "MusicContainerInvalid"),
            (kgg.as_slice(), 140, 1024, 3, "MusicContainerKeyRequired"),
            (b"extra".as_slice(), 4, 64, 1, "MusicContainerReadChanged"),
            (b"short".as_slice(), 6, 64, 1, "MusicContainerReadChanged"),
            (b"limit".as_slice(), 5, 4, 1, "MusicContainerLimit"),
        ] {
            let mut output = Vec::new();
            assert_eq!(prepare_container(&mut &input[..], &mut output, length, limit, format).unwrap_err(), error);
            assert!(output.is_empty());
        }
    }
}
