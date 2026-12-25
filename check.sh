#!/usr/bin/env bash
set -euo pipefail

REPORT="${RUNNER_TEMP:-.}/pq-tls-readiness.json"
SUMMARY="${GITHUB_STEP_SUMMARY:-/dev/null}"
OUTPUT="${GITHUB_OUTPUT:-/dev/null}"

if [[ -n "${INPUT_HOSTS_FILE:-}" && -f "${INPUT_HOSTS_FILE}" ]]; then
  HOSTS_ARG=(--hosts-file "${INPUT_HOSTS_FILE}")
  TARGET_DESC="\`${INPUT_HOSTS_FILE}\`"
elif [[ -n "${INPUT_HOSTS:-}" ]]; then
  HOSTS_ARG=(--hosts "${INPUT_HOSTS}")
  TARGET_DESC="\`${INPUT_HOSTS}\`"
else
  echo "::error::pq-tls-check-action: provide either 'hosts' or 'hosts-file'."
  exit 2
fi

set +e
voidly-verify pq-tls "${HOSTS_ARG[@]}" --workers "${INPUT_WORKERS:-8}" --json -o "${REPORT}"
PROBE_RC=$?
set -e

if [[ ! -s "${REPORT}" ]]; then
  echo "::error::voidly-verify pq-tls exited ${PROBE_RC} without writing ${REPORT}."
  exit 1
fi

python3 - "${REPORT}" "${SUMMARY}" "${OUTPUT}" "${INPUT_FAIL_ON_CLASSICAL:-true}" "${TARGET_DESC}" <<'PY'
import json, os, sys

report_path, summary_path, output_path, fail_on_classical, target_desc = sys.argv[1:6]
d = json.load(open(report_path))
total = d.get("hosts_total", 0)
hybrid = d.get("pq_hybrid_ok", 0)
classical = d.get("pq_hybrid_absent", 0)
errors = d.get("probe_errors", 0)

with open(output_path, "a") as f:
    f.write(f"hosts-total={total}\nhybrid-ok={hybrid}\nclassical={classical}\nprobe-errors={errors}\nreport-json={report_path}\n")

rows = []
for r in d.get("results", []):
    if r.get("error"):
        verdict = f"error: {r['error']}"
    elif r.get("pq_kex"):
        verdict = "hybrid PQ"
    else:
        verdict = "classical"
    rows.append("| `{}` | {} | {} | {} |".format(
        r.get("host", "?"),
        verdict,
        r.get("group") or "-",
        r.get("tls_version") or "-",
    ))

lines = [
    "### Post-quantum TLS readiness",
    "",
    f"Targets: {target_desc} · scanned `{d.get('scanned_at','?')}`",
    "",
    f"**{hybrid}/{total}** hybrid post-quantum KEX · **{classical}** classical · **{errors}** probe errors",
    "",
    "| Host | Verdict | Group | TLS |",
    "| --- | --- | --- | --- |",
    *rows,
    "",
    "Probe: `" + str(d.get("probe", "")) + "` · vantage: " + str(d.get("vantage", "single host")) + ".",
    "",
    "Scope: this measures the TLS 1.3 key exchange only. CertificateVerify and WebPKI trust are still classical; "
    "a hybrid KEX is one leg of post-quantum readiness, not the whole of it.",
    "",
    "Reproduce locally: `pip install voidly-verify==" + os.environ.get("INPUT_VERSION", "0.2.5") + "` then "
    "`voidly-verify pq-tls --hosts ...`. See <https://voidly-verify-docs.pages.dev/?utm_source=github-action&utm_medium=ci&utm_campaign=pq_tls_check>.",
]

if classical > 0:
    lines += [
        "",
        "**Next step:** " + str(classical) + " host(s) here still negotiate a classical key exchange. "
        "The $49 one-time Pre-Q-Day TLS Readiness Brief takes up to 10 hostnames and returns a two-page PDF within "
        "48 hours: per-host handshake evidence, what a classical X25519 answer means for harvest-now-decrypt-later, "
        "and a 90-day checklist for whoever runs your edge: "
        "<https://voidly.ai/pq-brief?utm_source=github_action&utm_medium=ci_summary&utm_campaign=pq_tls_check>.",
        "",
        "Chasing one of those vendors? Free copy-paste email template (three questions, no pitch, "
        "your name on it): <https://voidly.ai/pq-ask.txt?utm_source=github_action&utm_medium=ci_summary&utm_campaign=pq_tls_check>.",
    ]
with open(summary_path, "a") as f:
    f.write("\n".join(lines) + "\n")

should_fail = str(fail_on_classical).strip().lower() in ("true", "1", "yes") and classical > 0
if should_fail:
    print(f"::error::{classical} host(s) completed the TLS handshake without a hybrid post-quantum key exchange.")
    sys.exit(1)
print(f"pq-tls-check: {hybrid}/{total} hybrid, {classical} classical, {errors} errors")
PY
