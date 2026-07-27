# M3 Baseline Mapping

## Route authority

```text
ROUTE_DOCUMENT_PATH = docs/M3_ROUTE_FREEZE_V1.0.md
ROUTE_DOCUMENT_INTERNAL_REVISION = V1.1
ROUTE_FILENAME_REVISION_MISMATCH = YES
ROUTE_FILENAME_REVISION_MISMATCH_CLASS = DOCUMENT_NAMING_DEBT
```

The filename mismatch is recorded and is not an implementation blocker. The
frozen route document is read-only for M3 implementation.

## Canonical stimulus mapping

| Frozen-document wording | Implementation identifier |
|---|---|
| `AD9361 TX / DAC1` | `AD9361_TX1` |
| `AD9361 TX/DAC1` | `AD9361_TX1` |
| `AD9361 TX` in the current single-source context | `AD9361_TX1` |
| historical `AN9767@J20` route | `OPTIONAL / DEFERRED_TO_M7` |

All new configuration, register, log, report and test fields use:

```text
AD9361_TX1_PHYSICAL_PORT
AD9361_TX1_FREQUENCY_HZ
AD9361_TX1_ATTENUATION_DB
AD9361_TX1_MODE
AD9361_TX1_WAVEFORM_OR_SOURCE
AD9361_TX1_STATE
```

AD9361_TX1 is an external analog stimulus only. It is not connected to either
`source_mux` or `m3_dma_source_mux`.
