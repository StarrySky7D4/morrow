//! Bounded parsing of the supplied chain's intersected time window. This is
//! neither chain/signature validation nor a trust-anchor decision.
use crate::{Result, err};
use rustls_pki_types::{CertificateDer, pem::PemObject};
use x509_parser::{certificate::X509Certificate, prelude::FromDer};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct TlsValidity {
    /// Inclusive Unix seconds, intersected over all supplied certificates.
    pub not_before: i64,
    pub not_after: i64,
}

impl TlsValidity {
    pub fn from_pem(bytes: &[u8]) -> Result<Self> {
        if bytes.is_empty() || bytes.len() > 65_536 {
            return Err("invalid TLS certificate validity".into());
        }
        let mut window = Self {
            not_before: i64::MIN,
            not_after: i64::MAX,
        };
        let mut count = 0;
        for der in CertificateDer::pem_slice_iter(bytes) {
            if count == 16 {
                return Err("invalid TLS certificate validity".into());
            }
            let der = der.map_err(|_| "invalid TLS certificate validity")?;
            let (remaining, cert) = X509Certificate::from_der(der.as_ref())
                .map_err(|_| "invalid TLS certificate validity")?;
            let validity = cert.validity();
            let before = validity.not_before.timestamp();
            let after = validity.not_after.timestamp();
            if !remaining.is_empty()
                || before > after
                || before < -62_135_596_800
                || after > 253_402_300_799
            {
                return Err("invalid TLS certificate validity".into());
            }
            window.not_before = window.not_before.max(before);
            window.not_after = window.not_after.min(after);
            count += 1;
        }
        if count == 0 || window.not_before > window.not_after {
            return Err("invalid TLS certificate validity".into());
        }
        Ok(window)
    }

    /// Same whole-second inclusive comparison as TLS clients. The host's
    /// authorization window is half-open milliseconds, so include notAfter's
    /// second by expiring at the next second. Pre-epoch expiry cannot run now.
    pub fn authority_window(self) -> Result<(u64, u64)> {
        let before = u64::try_from(self.not_before.max(0)).map_err(err)?
            .checked_mul(1000)
            .ok_or("invalid TLS certificate validity")?;
        let after = u64::try_from(
            self.not_after
                .checked_add(1)
                .ok_or("invalid TLS certificate validity")?,
        ).map_err(err)?
        .checked_mul(1000)
        .ok_or("invalid TLS certificate validity")?;
        if before >= after {
            return Err("invalid TLS certificate validity".into());
        }
        Ok((before, after))
    }
}
