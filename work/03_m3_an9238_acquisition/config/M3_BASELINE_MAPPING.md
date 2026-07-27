# M3 Baseline Mapping

## Route authority

```text
ROUTE_DOCUMENT_PATH = docs/M3_ROUTE_FREEZE_V1.2.md
ROUTE_DOCUMENT_REVISION = V1.2
ROUTE_DOCUMENT_STATUS = CANONICAL
SUPERSEDES = docs/M3_ROUTE_FREEZE_V1.0.md internal V1.1
CORRECTION = AD9361/AN9767 hardware identity error
```

## Formal identifiers

```text
STIMULUS_SOURCE = AN9767_DAC1
ACTIVE_ADC_INPUT = AN9238_AD1
DAC_CONNECTOR = J20
ADC_CONNECTOR = J21
```

AN9767 is an independent external analog stimulus after its PL digital
interface. It is not a DMA source. M3 adds only a bounded safe test source;
the complete AN9767 DAC subsystem remains deferred to M7.

The old V1.1 route and evidence remain in history for audit but are explicitly
superseded and must not be used for the current implementation or PASS claims.
