use super::{io, witness::drain};
use std::io::Read;
#[test]
fn interrupted_reader_consumes_finite_attempts_without_fabricating_eof() {
    struct Interrupted {
        attempts: usize,
    }
    impl Read for Interrupted {
        fn read(&mut self, _: &mut [u8]) -> io::Result<usize> {
            self.attempts += 1;
            Err(io::Error::from(io::ErrorKind::Interrupted))
        }
    }
    let mut reader = Interrupted { attempts: 0 };
    let mut bytes = vec![];
    let mut eof = false;
    let mut discarded = 0;
    drain(&mut reader, &mut bytes, &mut eof, &mut discarded).unwrap();
    assert_eq!(reader.attempts, 32);
    assert!(!eof);
    assert!(bytes.is_empty());
    assert_eq!(discarded, 0);
    // Uneven real-read sizes must not overrun the per-poll byte cap.
    struct Uneven {
        total: usize,
    }
    impl Read for Uneven {
        fn read(&mut self, buf: &mut [u8]) -> io::Result<usize> {
            let n = if self.total == 0 { 1 } else { buf.len() };
            buf[..n].fill(b'x');
            self.total += n;
            Ok(n)
        }
    }
    let mut reader = Uneven { total: 0 };
    drain(&mut reader, &mut bytes, &mut eof, &mut discarded).unwrap();
    assert_eq!(reader.total, 32 * 1024);
    assert_eq!(bytes.len(), 32 * 1024);
    assert!(!eof);
    assert_eq!(discarded, 0);
}
