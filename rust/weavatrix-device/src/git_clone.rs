use std::ffi::{CStr, c_char};
use std::path::Path;

use blazingly_json::json;
use git2::{
    Cred, CredentialType, FetchOptions, RemoteCallbacks, RemoteRedirect,
    build::{CheckoutBuilder, RepoBuilder},
};

use crate::{error_json, owned};

/// Clones a single HTTPS branch. The response string is freed by weavatrix_device_free.
///
/// # Safety
/// Non-null arguments must point to valid NUL-terminated strings for this call.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn weavatrix_device_clone(
    remote: *const c_char,
    destination: *const c_char,
    branch: *const c_char,
    token: *const c_char,
) -> *mut c_char {
    let read = |pointer: *const c_char| {
        if pointer.is_null() {
            Ok("")
        } else {
            unsafe { CStr::from_ptr(pointer) }
                .to_str()
                .map_err(|e| e.to_string())
        }
    };
    let result = (|| {
        clone_repository(
            read(remote)?,
            read(destination)?,
            read(branch)?,
            read(token)?,
        )
    })();
    let message = result.unwrap_or_else(|error| error_json(&error));
    owned(&message)
}

fn clone_repository(
    remote: &str,
    destination: &str,
    branch: &str,
    token: &str,
) -> Result<String, String> {
    let origin = url::Url::parse(remote).map_err(|_| "Invalid Git URL.".to_owned())?;
    if origin.scheme() != "https"
        || origin.host_str().is_none()
        || !origin.username().is_empty()
        || origin.password().is_some()
    {
        return Err("Enter an HTTPS Git URL without credentials.".to_owned());
    }
    let mut callbacks = RemoteCallbacks::new();
    let mut credentials_offered = false;
    callbacks.credentials(|challenge, _, allowed| {
        let same_host = url::Url::parse(challenge).ok().is_some_and(|url| {
            url.scheme() == "https" && url.host_str() == Some("github.com") && url.port().is_none()
        });
        if same_host
            && origin.host_str() == Some("github.com")
            && origin.port().is_none()
            && !token.is_empty()
            && !credentials_offered
            && allowed.contains(CredentialType::USER_PASS_PLAINTEXT)
        {
            credentials_offered = true;
            Cred::userpass_plaintext("x-access-token", token)
        } else {
            Err(git2::Error::from_str(
                "Repository credentials are unavailable or were rejected.",
            ))
        }
    });
    let mut fetch = FetchOptions::new();
    fetch
        .depth(1)
        .remote_callbacks(callbacks)
        .follow_redirects(RemoteRedirect::None);
    let mut checkout = CheckoutBuilder::new();
    checkout.disable_filters(true);
    let mut builder = RepoBuilder::new();
    builder.fetch_options(fetch).with_checkout(checkout);
    builder.remote_create(|repo, name, url| {
        repo.config()?.set_bool("core.symlinks", false)?;
        repo.remote(name, url)
    });
    if !branch.is_empty() {
        builder.branch(branch);
    }
    let repository = builder
        .clone(remote, Path::new(destination))
        .map_err(|e| e.message().to_owned())?;
    let head = repository.head().map_err(|e| e.message().to_owned())?;
    let revision = head
        .peel_to_commit()
        .map_err(|e| e.message().to_owned())?
        .id()
        .to_string();
    blazingly_json::to_string(&json!({"branch": head.shorthand().ok(), "revision": revision}))
        .map_err(|e| e.to_string())
}
