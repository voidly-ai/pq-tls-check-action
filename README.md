# Post-Quantum TLS Readiness Check (GitHub Action)

Fails your build when a host you ship to still negotiates a **classical** TLS 1.3 key exchange.

This action wraps [`voidly-verify`](https://github.com/voidly-ai/voidly-verify) `pq-tls`: it probes each host with
`openssl s_client -tls1_3 -groups X25519MLKEM768:X25519`, writes a Markdown table to the job summary, exports counts as
step outputs, and exits non-zero if any host fell back to `X25519` alone.

Zero dependencies in the probe itself — `voidly-verify` is stdlib-only Python.

```yaml
name: pq-readiness
on: [push, workflow_dispatch]

jobs:
  pq-tls:
    runs-on: ubuntu-latest
    steps:
      - uses: voidly-ai/pq-tls-check-action@v1
        with:
          hosts: 'example.com,api.example.com'
          fail-on-classical: 'true'
```

Or keep the list in a file (one hostname per line, `#` comments allowed):

```yaml
      - uses: voidly-ai/pq-tls-check-action@v1
        with:
          hosts-file: 'hosts.txt'
          fail-on-classical: 'false'   # warn only while you migrate
```

## Inputs

| Input | Default | Notes |
| --- | --- | --- |
| `hosts` | `''` | Comma-separated hostnames. Required unless `hosts-file` is set. |
| `hosts-file` | `''` | One hostname per line. |
| `fail-on-classical` | `'true'` | `true` fails the job when any host completes the handshake without a hybrid PQ KEX. `false` warns only. |
| `workers` | `'8'` | Concurrent probes. |
| `voidly-verify-version` | `'0.2.5'` | Pinned release installed from PyPI. |

## Outputs

| Output | Meaning |
| --- | --- |
| `hosts-total` | Hosts probed. |
| `hybrid-ok` | Hosts that negotiated a hybrid post-quantum key exchange. |
| `classical` | Hosts that completed the handshake with a classical key exchange. |
| `probe-errors` | Hosts that could not be probed. |
| `report-json` | Path to the raw JSON report (`voidly-pq-tls-readiness/v1`). |

Use the outputs to gate a deploy, or upload `pq-tls-readiness.json` as a build artifact:

```yaml
      - uses: voidly-ai/pq-tls-check-action@v1
        id: pq
        with:
          hosts: 'example.com'
      - uses: actions/upload-artifact@v4
        with:
          name: pq-tls-readiness
          path: ${{ steps.pq.outputs.report-json }}
```

## What this measures — and what it does not

The probe checks the **TLS 1.3 key exchange group only**. It does not check `CertificateVerify` signature algorithms,
WebPKI trust chains, or application-layer crypto — those are still classical on most of the web. A hybrid KEX is one leg
of post-quantum readiness, not the whole of it. Results are a single vantage point at a single point in time.

## If a host fails: the $49 Pre-Q-Day TLS Readiness Brief

When the scan finds hosts still on classical `X25519`, the CI summary links to the
[Pre-Q-Day TLS Readiness Brief](https://voidly.ai/pq-brief?utm_source=github&utm_medium=readme&utm_campaign=pq_tls_check) —
a $49 one-time, two-page PDF covering up to 10 hostnames within 48 hours: per-host handshake evidence, what a
classical answer means for harvest-now-decrypt-later, and a 90-day checklist for whoever runs your edge.
You can ignore it and keep running the free probe — the action never changes behaviour based on it.

## Run it locally

```bash
pip install voidly-verify==0.2.5
voidly-verify pq-tls --hosts cloudflare.com,github.com,google.com --json
```

Reference output from 2026-12-24 (`cloudflare.com` and `google.com` → `X25519MLKEM768`, `github.com` → `X25519`):

```
2 hybrid / 1 classical / 0 errors  (0.3 s, 3 hosts)
```

The same probe is what powers the public [Pre-Q-Day Post-Quantum TLS Readiness tracker](https://voidly-pq-readiness.pages.dev/?utm_source=github&utm_medium=readme&utm_campaign=pq_tls_check)
(82 hosts, 68 hybrid / 9 classical / 5 errors at last scan) and the
[docs site](https://voidly-verify-docs.pages.dev/?utm_source=github&utm_medium=readme&utm_campaign=pq_tls_check).

If you want a desktop VPN that actually negotiates post-quantum on the wire — ML-KEM-1024 + Classic McEliece + X25519,
strict PQ mode, optional second hop — that is [Voidly VPN](https://voidly.ai/pricing?utm_source=github&utm_medium=action_readme&utm_campaign=pq_tls_check).
Paid plans start at $9/mo billed annually; cancel online any time.

## License

MIT
