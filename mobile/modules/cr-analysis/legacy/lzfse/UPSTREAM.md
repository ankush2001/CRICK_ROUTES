# LZFSE decoder provenance

Unmodified decoder source from https://github.com/lzfse/lzfse, commit `e634ca58b4821d9f3d560cdc6df5dec02ffc93fd` (retrieved 2026-10-12). Apple BSD-3-Clause license retained in LICENSE and source headers. Only decoder compilation units and required headers are included. Android uses this reference decoder for existing CRBK/LZFSE backups; iOS uses the OS Compression framework. Output is bounded to 25 MiB plus one overflow byte. Retain the license in app legal acknowledgements when distributing binaries.
