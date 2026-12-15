//! C ABI around the current `weavatrix-rust` engine.
//!
//! The iOS app links this static library. Git cloning is handled separately
//! from analysis, which reads a repository directory without network access.

mod git_clone;

use blazingly_json::{Value, json};
use std::ffi::{CStr, CString, c_char};
use std::path::Path;
use std::ptr;
use weavatrix_rust::{VERSION, Weavatrix, operations};

/// UTF-8 JSON graph, or `{"error":"..."}` when analysis cannot run.
///
/// The caller owns the string and must pass it to [`weavatrix_device_free`].
#[unsafe(no_mangle)]
pub extern "C" fn weavatrix_device_analyze(root: *const c_char) -> *mut c_char {
    let message = match analyze_c(root) {
        Ok(json) => json,
        Err(error) => error_json(&error),
    };
    owned(&message)
}

/// `weavatrix-rust <version>` compiled into this binary.
///
/// The caller owns the string and must pass it to [`weavatrix_device_free`].
#[unsafe(no_mangle)]
pub extern "C" fn weavatrix_device_version() -> *mut c_char {
    owned(&format!("weavatrix-rust {VERSION}"))
}

/// Releases a string returned by this library.
#[unsafe(no_mangle)]
pub extern "C" fn weavatrix_device_free(pointer: *mut c_char) {
    if pointer.is_null() {
        return;
    }
    drop(unsafe { CString::from_raw(pointer) });
}

fn analyze_c(root: *const c_char) -> Result<String, String> {
    if root.is_null() {
        return Err("missing repository path".to_owned());
    }
    let text = unsafe { CStr::from_ptr(root) }
        .to_str()
        .map_err(|_| "repository path is not utf-8".to_owned())?;
    analyze_path(Path::new(text))
}

fn analyze_path(root: &Path) -> Result<String, String> {
    if !root.is_dir() {
        return Err(format!(
            "repository path is not a directory: {}",
            root.display()
        ));
    }
    let mut engine = Weavatrix::open(root).map_err(|error| error.to_string())?;
    let mut value = engine.state().snapshot().legacy_value();
    let name = root
        .file_name()
        .and_then(|value| value.to_str())
        .unwrap_or("repository");
    if let Some(object) = value.as_object_mut() {
        object.insert("name".to_owned(), Value::String(name.to_owned()));
        object.insert(
            "engine".to_owned(),
            Value::String(format!("weavatrix-rust {VERSION}")),
        );
        object.insert("health".to_owned(), measure_health(&mut engine));
        object.insert("architecture".to_owned(), measure_architecture(&mut engine));
    }
    blazingly_json::to_string(&value).map_err(|error| error.to_string())
}

fn measure_health(engine: &mut Weavatrix) -> Value {
    match operations::call(engine, "run_audit", json!({ "max_findings": 8 })) {
        Ok(report) => project_health(&report),
        Err(error) => json!({ "status": "UNAVAILABLE", "reason": error }),
    }
}

fn measure_architecture(engine: &mut Weavatrix) -> Value {
    let summary = operations::call(
        engine,
        "architecture_inventory",
        json!({ "detail": "summary" }),
    );
    let contract = operations::call(engine, "verify_architecture", json!({}));
    match (summary, contract) {
        (Ok(summary), Ok(contract)) => project_architecture(&summary, &contract),
        (Err(error), _) | (_, Err(error)) => json!({
            "contract_state": "UNAVAILABLE",
            "reason": error
        }),
    }
}

fn project_health(report: &Value) -> Value {
    json!({
        "status": text(&report["status"], "UNAVAILABLE"),
        "dependencies": {
            "status": text(&report["dependency_report"]["status"], "UNAVAILABLE"),
            "declared": number(&report["dependency_report"]["declared"]),
            "findings_total": number(&report["dependency_report"]["findings_total"]),
            "findings": project_findings(&report["dependency_report"]["findings"], 8)
        },
        "runtime": {
            "status": text(&report["runtime_report"]["status"], "UNAVAILABLE"),
            "files_scanned": number(&report["runtime_report"]["files_scanned"]),
            "findings_total": number(&report["runtime_report"]["findings_total"]),
            "findings": project_findings(&report["runtime_report"]["findings"], 8)
        },
        "tests": {
            "status": text(&report["test_report"]["status"], "NOT_MEASURED"),
            "reason": text(&report["test_report"]["execution"]["reason"], "")
        },
        "cycles": report["cycles"].as_array().map_or(0, Vec::len),
        "diagnostics": report["findings"].as_array().map_or(0, Vec::len)
    })
}

fn project_architecture(summary: &Value, contract: &Value) -> Value {
    let violations = array_len(&contract["new"]) + array_len(&contract["existing"]);
    json!({
        "contract_state": text(&contract["state"], "NOT_CONFIGURED"),
        "enforceable": contract["enforceable"].as_bool().unwrap_or(false),
        "violations": violations,
        "violation_samples": violation_samples(contract),
        "status": text(&summary["status"], "COMPLETE"),
        "components_total": number(&summary["components_total"]),
        "components": summary["components"].as_array().map_or_else(Vec::new, |items| {
            items.iter().take(12).map(|component| json!({
                "path": text(&component["path"], ""),
                "files": number(&component["files"])
            })).collect()
        }),
        "packages_total": number(&summary["packages_total"]),
        "packages": summary["packages"].as_array().map_or_else(Vec::new, |items| {
            items.iter().take(12).map(|package| json!({
                "name": text(&package["name"], ""),
                "path": text(&package["path"], ""),
                "ecosystem": text(&package["ecosystem"], "")
            })).collect()
        }),
        "edges_total": number(&summary["edges_total"]),
        "coupling": summary["coupling"].as_array().map_or_else(Vec::new, |items| {
            items.iter().take(8).map(|edge| json!({
                "from": text(&edge["from"], ""),
                "to": text(&edge["to"], ""),
                "relation": text(&edge["relation"], ""),
                "occurrences": number(&edge["occurrences"])
            })).collect()
        }),
        "cycles_total": number(&summary["cycle_candidates"]["total"]),
        "hypotheses": summary["architecture_hypotheses"]["hypotheses"]
            .as_array()
            .map_or_else(Vec::new, |items| {
                items.iter().map(|item| json!({
                    "name": text(&item["name"], ""),
                    "status": text(&item["status"], ""),
                    "dimension": text(&item["dimension"], "")
                })).collect()
            })
    })
}

fn project_findings(value: &Value, max: usize) -> Vec<Value> {
    value.as_array().map_or_else(Vec::new, |items| {
        items
            .iter()
            .take(max)
            .map(|finding| {
                json!({
                    "severity": text(&finding["severity"], "low"),
                    "rule": text(&finding["rule"], ""),
                    "message": text(&finding["message"], ""),
                    "file": finding["file"].as_str().or(finding["manifest"].as_str()).unwrap_or(""),
                    "line": finding["line"].as_u64(),
                    "package": text(&finding["package"], "")
                })
            })
            .collect()
    })
}

fn violation_samples(contract: &Value) -> Vec<Value> {
    contract["new"]
        .as_array()
        .into_iter()
        .chain(contract["existing"].as_array())
        .flatten()
        .take(6)
        .map(|item| {
            let rule = item["rule"]["id"]
                .as_str()
                .or(item["rule"].as_str())
                .unwrap_or("rule");
            let detail = item["evidence"]["kind"]
                .as_str()
                .or(item["category"].as_str())
                .unwrap_or("");
            json!({ "rule": rule, "detail": detail })
        })
        .collect()
}

fn text(value: &Value, fallback: &str) -> String {
    value.as_str().unwrap_or(fallback).to_owned()
}

fn number(value: &Value) -> u64 {
    value.as_u64().unwrap_or(0)
}

fn array_len(value: &Value) -> usize {
    value.as_array().map_or(0, Vec::len)
}

fn error_json(message: &str) -> String {
    blazingly_json::to_string(&Value::Object(blazingly_json::Map::from_iter([(
        "error".to_owned(),
        Value::String(message.to_owned()),
    )])))
    .unwrap_or_else(|_| "{\"error\":\"engine failed\"}".to_owned())
}

fn owned(text: &str) -> *mut c_char {
    CString::new(text).map_or(ptr::null_mut(), CString::into_raw)
}

#[cfg(test)]
mod tests {
    use super::analyze_path;
    use std::fs;
    use std::path::PathBuf;

    #[test]
    fn analyzes_a_local_tree_without_a_relay() {
        let root = PathBuf::from(std::env::temp_dir())
            .join(format!("weavatrix-device-{}", std::process::id()));
        let _ = fs::remove_dir_all(&root);
        fs::create_dir_all(root.join("Sources")).unwrap();
        fs::write(
            root.join("Sources/Auth.swift"),
            "import Foundation\nstruct Token {\n    func parse() -> Int { 1 }\n}\nfunc login() {}\n",
        )
        .unwrap();

        let json = analyze_path(&root).unwrap();
        assert!(json.contains("Auth.swift"), "{json}");
        assert!(json.contains("weavatrix-rust"), "{json}");
        assert!(json.contains("\"health\""), "{json}");
        assert!(json.contains("\"architecture\""), "{json}");
        assert!(json.contains("\"contract_state\""), "{json}");
        assert!(!json.contains("\"error\""));

        let _ = fs::remove_dir_all(&root);
    }
}
