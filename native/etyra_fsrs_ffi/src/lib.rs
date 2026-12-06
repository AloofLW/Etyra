use std::ffi::{CStr, CString, c_char};
use std::time::Instant;

use fsrs::{
    ComputeParametersInput, DEFAULT_PARAMETERS, FSRS, FSRSError, FSRSItem, FSRSReview, MemoryState,
    ModelEvaluation, compute_parameters,
};
use serde::{Deserialize, Serialize};

const ENGINE_NAME: &str = "fsrs-rs";
const ENGINE_VERSION: &str = "6.6.2";
const ALGORITHM_VERSION: &str = "fsrs-6";
const PARAMETER_COUNT: usize = 21;

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct ErrorResponse<'a> {
    ok: bool,
    error_code: &'a str,
    message: String,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct VersionResponse<'a> {
    ok: bool,
    engine_name: &'a str,
    engine_version: &'a str,
    algorithm_version: &'a str,
    parameter_count: usize,
    default_weights: Vec<f64>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct ReviewInput {
    rating: u32,
    delta_days: i64,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct ItemInput {
    reviews: Vec<ReviewInput>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct EvaluateRequest {
    weights: Vec<f64>,
    items: Vec<ItemInput>,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct MetricsPayload {
    log_loss: f64,
    rmse_bins: f64,
    sample_count: usize,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct EvaluateResponse {
    ok: bool,
    log_loss: f64,
    rmse_bins: f64,
    sample_count: usize,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct OptimizeRequest {
    baseline_weights: Vec<f64>,
    items: Vec<ItemInput>,
    #[serde(default = "default_true")]
    enable_short_term: bool,
}

fn default_true() -> bool {
    true
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct OptimizeResponse<'a> {
    ok: bool,
    engine_name: &'a str,
    engine_version: &'a str,
    algorithm_version: &'a str,
    optimized_weights: Vec<f64>,
    baseline_metrics: MetricsPayload,
    optimized_metrics: MetricsPayload,
    improved_over_baseline: bool,
    elapsed_milliseconds: u64,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct MemoryStateInput {
    stability: f64,
    difficulty: f64,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct NextStatesRequest {
    weights: Vec<f64>,
    desired_retention: f64,
    elapsed_days: u32,
    memory_state: Option<MemoryStateInput>,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct SingleNextStatePayload {
    stability: f64,
    difficulty: f64,
    interval: f64,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct NextStatesResponse {
    ok: bool,
    again: SingleNextStatePayload,
    hard: SingleNextStatePayload,
    good: SingleNextStatePayload,
    easy: SingleNextStatePayload,
}

fn into_c_string(json: String) -> *mut c_char {
    // JSON serialization never emits interior NUL bytes; guard defensively.
    let sanitized = if json.contains('\0') {
        json.replace('\0', "")
    } else {
        json
    };
    match CString::new(sanitized) {
        Ok(cstr) => cstr.into_raw(),
        Err(_) => CString::new(
            r#"{"ok":false,"errorCode":"fsrs.serialization_error","message":"failed to build C string"}"#,
        )
        .expect("static ASCII error JSON has no NUL bytes")
        .into_raw(),
    }
}

fn serialize_json<T: Serialize>(value: &T) -> *mut c_char {
    match serde_json::to_string(value) {
        Ok(json) => into_c_string(json),
        Err(err) => into_c_string(format!(
            r#"{{"ok":false,"errorCode":"fsrs.serialization_error","message":{:?}}}"#,
            err.to_string()
        )),
    }
}

fn error_json(error_code: &str, message: impl Into<String>) -> *mut c_char {
    serialize_json(&ErrorResponse {
        ok: false,
        error_code,
        message: message.into(),
    })
}

fn map_fsrs_error(err: FSRSError) -> (&'static str, String) {
    match err {
        FSRSError::NotEnoughData => (
            "fsrs.not_enough_data",
            "Not enough valid review data to run FSRS operation.".to_string(),
        ),
        FSRSError::Interrupted => (
            "fsrs.interrupted",
            "FSRS operation was interrupted.".to_string(),
        ),
        FSRSError::InvalidParameters => (
            "fsrs.invalid_parameters",
            "FSRS parameters are invalid.".to_string(),
        ),
        FSRSError::OptimalNotFound => (
            "fsrs.optimal_not_found",
            "Could not converge on optimal FSRS parameters.".to_string(),
        ),
        FSRSError::InvalidInput => (
            "fsrs.invalid_input",
            "Review history input is invalid.".to_string(),
        ),
        FSRSError::InvalidDeckSize => (
            "fsrs.invalid_deck_size",
            "Invalid deck size for FSRS operation.".to_string(),
        ),
    }
}

fn parse_request_str<'a>(ptr: *const c_char) -> Result<&'a str, (&'static str, String)> {
    if ptr.is_null() {
        return Err(("fsrs.invalid_input", "Null request JSON pointer.".to_string()));
    }
    // SAFETY: Caller passes a valid NUL-terminated UTF-8 C string for the duration of the FFI call.
    let cstr = unsafe { CStr::from_ptr(ptr) };
    cstr.to_str()
        .map_err(|_| ("fsrs.invalid_input", "Request JSON is not valid UTF-8.".to_string()))
}

fn parse_weights(weights: &[f64]) -> Result<Vec<f32>, (&'static str, String)> {
    if weights.len() != PARAMETER_COUNT {
        return Err((
            "fsrs.invalid_parameters",
            format!("Expected {PARAMETER_COUNT} FSRS-6 weights, got {}.", weights.len()),
        ));
    }
    let mut converted = Vec::with_capacity(PARAMETER_COUNT);
    for (idx, &w) in weights.iter().enumerate() {
        if !w.is_finite() {
            return Err((
                "fsrs.invalid_parameters",
                format!("Weight at index {idx} is not finite."),
            ));
        }
        let f = w as f32;
        if !f.is_finite() {
            return Err((
                "fsrs.invalid_parameters",
                format!("Weight at index {idx} overflows f32."),
            ));
        }
        converted.push(f);
    }
    Ok(converted)
}

fn parse_items(items: &[ItemInput]) -> Result<Vec<FSRSItem>, (&'static str, String)> {
    if items.is_empty() {
        return Err(("fsrs.not_enough_data", "Training items list is empty.".to_string()));
    }
    let mut out = Vec::with_capacity(items.len());
    for (item_idx, item) in items.iter().enumerate() {
        if item.reviews.is_empty() {
            return Err((
                "fsrs.invalid_input",
                format!("Item {item_idx} has no reviews."),
            ));
        }
        let mut reviews = Vec::with_capacity(item.reviews.len());
        for (rev_idx, rev) in item.reviews.iter().enumerate() {
            if !(1..=4).contains(&rev.rating) {
                return Err((
                    "fsrs.invalid_input",
                    format!(
                        "Item {item_idx} review {rev_idx} has out-of-range rating {}.",
                        rev.rating
                    ),
                ));
            }
            if rev.delta_days < 0 || rev.delta_days > u32::MAX as i64 {
                return Err((
                    "fsrs.invalid_input",
                    format!(
                        "Item {item_idx} review {rev_idx} has invalid deltaDays {}.",
                        rev.delta_days
                    ),
                ));
            }
            reviews.push(FSRSReview {
                rating: rev.rating,
                delta_t: rev.delta_days as u32,
            });
        }
        out.push(FSRSItem { reviews });
    }
    Ok(out)
}

fn metrics_from_eval(eval: ModelEvaluation, sample_count: usize) -> Result<MetricsPayload, (&'static str, String)> {
    let log_loss = f64::from(eval.log_loss);
    let rmse_bins = f64::from(eval.rmse_bins);
    if !log_loss.is_finite() || !rmse_bins.is_finite() {
        return Err((
            "fsrs.invalid_input",
            "Evaluation produced non-finite metrics.".to_string(),
        ));
    }
    Ok(MetricsPayload {
        log_loss,
        rmse_bins,
        sample_count,
    })
}

fn evaluate_internal(weights: &[f32], items: Vec<FSRSItem>) -> Result<MetricsPayload, (&'static str, String)> {
    let sample_count = items.len();
    let model = FSRS::new(weights).map_err(map_fsrs_error)?;
    let eval = model.evaluate(items, |_| true).map_err(map_fsrs_error)?;
    metrics_from_eval(eval, sample_count)
}

#[unsafe(no_mangle)]
pub extern "C" fn etyra_fsrs_version_json() -> *mut c_char {
    let resp = VersionResponse {
        ok: true,
        engine_name: ENGINE_NAME,
        engine_version: ENGINE_VERSION,
        algorithm_version: ALGORITHM_VERSION,
        parameter_count: PARAMETER_COUNT,
        default_weights: DEFAULT_PARAMETERS.iter().map(|&w| f64::from(w)).collect(),
    };
    serialize_json(&resp)
}

#[unsafe(no_mangle)]
pub extern "C" fn etyra_fsrs_evaluate_json(request_json: *const c_char) -> *mut c_char {
    let raw = match parse_request_str(request_json) {
        Ok(s) => s,
        Err((code, msg)) => return error_json(code, msg),
    };
    let req: EvaluateRequest = match serde_json::from_str(raw) {
        Ok(r) => r,
        Err(err) => return error_json("fsrs.invalid_input", format!("Malformed JSON: {err}")),
    };
    let weights = match parse_weights(&req.weights) {
        Ok(w) => w,
        Err((code, msg)) => return error_json(code, msg),
    };
    let items = match parse_items(&req.items) {
        Ok(i) => i,
        Err((code, msg)) => return error_json(code, msg),
    };
    match evaluate_internal(&weights, items) {
        Ok(metrics) => serialize_json(&EvaluateResponse {
            ok: true,
            log_loss: metrics.log_loss,
            rmse_bins: metrics.rmse_bins,
            sample_count: metrics.sample_count,
        }),
        Err((code, msg)) => error_json(code, msg),
    }
}

#[unsafe(no_mangle)]
pub extern "C" fn etyra_fsrs_optimize_json(request_json: *const c_char) -> *mut c_char {
    let raw = match parse_request_str(request_json) {
        Ok(s) => s,
        Err((code, msg)) => return error_json(code, msg),
    };
    let req: OptimizeRequest = match serde_json::from_str(raw) {
        Ok(r) => r,
        Err(err) => return error_json("fsrs.invalid_input", format!("Malformed JSON: {err}")),
    };
    let baseline_weights = match parse_weights(&req.baseline_weights) {
        Ok(w) => w,
        Err((code, msg)) => return error_json(code, msg),
    };
    let items = match parse_items(&req.items) {
        Ok(i) => i,
        Err((code, msg)) => return error_json(code, msg),
    };

    let baseline_metrics = match evaluate_internal(&baseline_weights, items.clone()) {
        Ok(m) => m,
        Err((code, msg)) => return error_json(code, msg),
    };

    let started = Instant::now();
    let optimized_f32 = match compute_parameters(ComputeParametersInput {
        train_set: items.clone(),
        card_ids: None,
        progress: None,
        enable_short_term: req.enable_short_term,
        num_relearning_steps: Some(1),
        training_config: None,
    }) {
        Ok(w) => w,
        Err(err) => {
            let (code, msg) = map_fsrs_error(err);
            return error_json(code, msg);
        }
    };
    let elapsed_milliseconds = started.elapsed().as_millis() as u64;

    if optimized_f32.len() != PARAMETER_COUNT || optimized_f32.iter().any(|w| !w.is_finite()) {
        return error_json(
            "fsrs.invalid_parameters",
            "Optimizer returned non-finite or malformed FSRS-6 parameter vector.",
        );
    }

    let optimized_metrics = match evaluate_internal(&optimized_f32, items) {
        Ok(m) => m,
        Err((code, msg)) => return error_json(code, msg),
    };

    let improved_over_baseline = optimized_metrics.log_loss < baseline_metrics.log_loss;

    let resp = OptimizeResponse {
        ok: true,
        engine_name: ENGINE_NAME,
        engine_version: ENGINE_VERSION,
        algorithm_version: ALGORITHM_VERSION,
        optimized_weights: optimized_f32.into_iter().map(f64::from).collect(),
        baseline_metrics,
        optimized_metrics,
        improved_over_baseline,
        elapsed_milliseconds,
    };
    serialize_json(&resp)
}

#[unsafe(no_mangle)]
pub extern "C" fn etyra_fsrs_next_states_json(request_json: *const c_char) -> *mut c_char {
    let raw = match parse_request_str(request_json) {
        Ok(s) => s,
        Err((code, msg)) => return error_json(code, msg),
    };
    let req: NextStatesRequest = match serde_json::from_str(raw) {
        Ok(r) => r,
        Err(err) => return error_json("fsrs.invalid_input", format!("Malformed JSON: {err}")),
    };
    let weights = match parse_weights(&req.weights) {
        Ok(w) => w,
        Err((code, msg)) => return error_json(code, msg),
    };
    if !req.desired_retention.is_finite()
        || req.desired_retention <= 0.0
        || req.desired_retention >= 1.0
    {
        return error_json(
            "fsrs.invalid_input",
            "desiredRetention must be strictly between 0 and 1.",
        );
    }
    let state = match req.memory_state {
        Some(ms) => {
            if !ms.stability.is_finite() || !ms.difficulty.is_finite() {
                return error_json("fsrs.invalid_input", "Memory state contains non-finite values.");
            }
            Some(MemoryState {
                stability: ms.stability as f32,
                difficulty: ms.difficulty as f32,
            })
        }
        None => None,
    };
    let model = match FSRS::new(&weights) {
        Ok(m) => m,
        Err(err) => {
            let (code, msg) = map_fsrs_error(err);
            return error_json(code, msg);
        }
    };
    let next = match model.next_states(state, req.desired_retention as f32, req.elapsed_days) {
        Ok(n) => n,
        Err(err) => {
            let (code, msg) = map_fsrs_error(err);
            return error_json(code, msg);
        }
    };
    let resp = NextStatesResponse {
        ok: true,
        again: SingleNextStatePayload {
            stability: f64::from(next.again.memory.stability),
            difficulty: f64::from(next.again.memory.difficulty),
            interval: f64::from(next.again.interval),
        },
        hard: SingleNextStatePayload {
            stability: f64::from(next.hard.memory.stability),
            difficulty: f64::from(next.hard.memory.difficulty),
            interval: f64::from(next.hard.interval),
        },
        good: SingleNextStatePayload {
            stability: f64::from(next.good.memory.stability),
            difficulty: f64::from(next.good.memory.difficulty),
            interval: f64::from(next.good.interval),
        },
        easy: SingleNextStatePayload {
            stability: f64::from(next.easy.memory.stability),
            difficulty: f64::from(next.easy.memory.difficulty),
            interval: f64::from(next.easy.interval),
        },
    };
    serialize_json(&resp)
}

#[unsafe(no_mangle)]
pub extern "C" fn etyra_fsrs_free_string(ptr: *mut c_char) {
    if ptr.is_null() {
        return;
    }
    // SAFETY: Pointer was produced by CString::into_raw inside this library.
    unsafe {
        let _ = CString::from_raw(ptr);
    }
}

#[unsafe(no_mangle)]
pub extern "C" fn etyra_fsrs_keep_symbols() -> usize {
    (etyra_fsrs_version_json as *const () as usize)
        ^ (etyra_fsrs_evaluate_json as *const () as usize)
        ^ (etyra_fsrs_optimize_json as *const () as usize)
        ^ (etyra_fsrs_next_states_json as *const () as usize)
        ^ (etyra_fsrs_free_string as *const () as usize)
        | 1
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::Value;

    fn take_json(ptr: *mut c_char) -> Value {
        assert!(!ptr.is_null());
        let text = unsafe { CStr::from_ptr(ptr) }.to_str().unwrap().to_string();
        etyra_fsrs_free_string(ptr);
        serde_json::from_str(&text).unwrap()
    }

    fn call_with_json(f: extern "C" fn(*const c_char) -> *mut c_char, payload: &str) -> Value {
        let input = CString::new(payload).unwrap();
        take_json(f(input.as_ptr()))
    }

    fn synthetic_training_items(count: usize) -> Vec<serde_json::Value> {
        let mut items = Vec::with_capacity(count);
        for i in 0..count {
            let first_rating = match i % 4 {
                0 => 1,
                1 => 2,
                _ => 3,
            };
            let second_delta = ((i % 7) + 1) as u32;
            let second_rating = if i % 5 == 0 { 1 } else { 3 };
            items.push(serde_json::json!({
                "reviews": [
                    { "rating": first_rating, "deltaDays": 0 },
                    { "rating": second_rating, "deltaDays": second_delta }
                ]
            }));
            if items.len() < count && i % 3 == 0 {
                let third_delta = ((i % 14) + 3) as u32;
                let third_rating = if i % 6 == 0 { 2 } else { 3 };
                items.push(serde_json::json!({
                    "reviews": [
                        { "rating": first_rating, "deltaDays": 0 },
                        { "rating": second_rating, "deltaDays": second_delta },
                        { "rating": third_rating, "deltaDays": third_delta }
                    ]
                }));
            }
        }
        items.truncate(count);
        items
    }

    #[test]
    fn version_returns_fsrs6_metadata_and_21_weights() {
        let v = take_json(etyra_fsrs_version_json());
        assert_eq!(v["ok"], true);
        assert_eq!(v["engineName"], "fsrs-rs");
        assert_eq!(v["engineVersion"], "6.6.2");
        assert_eq!(v["algorithmVersion"], "fsrs-6");
        assert_eq!(v["parameterCount"], 21);
        assert_eq!(v["defaultWeights"].as_array().unwrap().len(), 21);
    }

    #[test]
    fn evaluate_and_optimize_succeed_on_420_synthetic_items() {
        let default_weights: Vec<f64> = DEFAULT_PARAMETERS.iter().map(|&w| f64::from(w)).collect();
        let items = synthetic_training_items(420);

        let eval_req = serde_json::json!({
            "weights": default_weights,
            "items": items
        });
        let eval_res = call_with_json(etyra_fsrs_evaluate_json, &eval_req.to_string());
        assert_eq!(eval_res["ok"], true);
        assert_eq!(eval_res["sampleCount"], 420);
        assert!(eval_res["logLoss"].as_f64().unwrap() > 0.0);
        assert!(eval_res["rmseBins"].as_f64().unwrap() >= 0.0);

        let opt_req = serde_json::json!({
            "baselineWeights": default_weights,
            "items": items,
            "enableShortTerm": true
        });
        let opt_res = call_with_json(etyra_fsrs_optimize_json, &opt_req.to_string());
        assert_eq!(opt_res["ok"], true);
        assert_eq!(opt_res["optimizedWeights"].as_array().unwrap().len(), 21);
        assert_eq!(opt_res["baselineMetrics"]["sampleCount"], 420);
        assert_eq!(opt_res["optimizedMetrics"]["sampleCount"], 420);
        assert!(opt_res["optimizedMetrics"]["logLoss"].as_f64().unwrap().is_finite());
    }

    #[test]
    fn invalid_inputs_and_null_pointers_fail_cleanly() {
        let null_res = take_json(etyra_fsrs_evaluate_json(std::ptr::null()));
        assert_eq!(null_res["ok"], false);
        assert_eq!(null_res["errorCode"], "fsrs.invalid_input");

        let bad_weights = call_with_json(
            etyra_fsrs_evaluate_json,
            r#"{"weights":[1.0,2.0],"items":[{"reviews":[{"rating":3,"deltaDays":0}]}]}"#,
        );
        assert_eq!(bad_weights["ok"], false);
        assert_eq!(bad_weights["errorCode"], "fsrs.invalid_parameters");

        let bad_rating = call_with_json(
            etyra_fsrs_optimize_json,
            &serde_json::json!({
                "baselineWeights": DEFAULT_PARAMETERS.iter().map(|&w| f64::from(w)).collect::<Vec<_>>(),
                "items": [{"reviews": [{"rating": 9, "deltaDays": 0}]}]
            })
            .to_string(),
        );
        assert_eq!(bad_rating["ok"], false);
        assert_eq!(bad_rating["errorCode"], "fsrs.invalid_input");

        etyra_fsrs_free_string(std::ptr::null_mut());
        assert_ne!(etyra_fsrs_keep_symbols(), 0);
    }

    #[test]
    fn next_states_computes_initial_and_subsequent_states() {
        let default_weights: Vec<f64> = DEFAULT_PARAMETERS.iter().map(|&w| f64::from(w)).collect();
        let first = call_with_json(
            etyra_fsrs_next_states_json,
            &serde_json::json!({
                "weights": default_weights,
                "desiredRetention": 0.90,
                "elapsedDays": 0,
                "memoryState": null
            })
            .to_string(),
        );
        assert_eq!(first["ok"], true);
        let good_s = first["good"]["stability"].as_f64().unwrap();
        let good_d = first["good"]["difficulty"].as_f64().unwrap();
        assert!((good_s - 2.3065).abs() < 1e-3);

        let second = call_with_json(
            etyra_fsrs_next_states_json,
            &serde_json::json!({
                "weights": default_weights,
                "desiredRetention": 0.90,
                "elapsedDays": 2,
                "memoryState": { "stability": good_s, "difficulty": good_d }
            })
            .to_string(),
        );
        assert_eq!(second["ok"], true);
        assert!(second["good"]["stability"].as_f64().unwrap() > good_s);
    }
}
