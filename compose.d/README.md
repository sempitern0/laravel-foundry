# compose.d — project extensions

Put one Compose file per extra service or adjustment here, named `NN-name.yaml`
(for example `10-meilisearch.yaml`). `make` and the Foundry scripts merge them in
name order after `compose.yaml` and the host's `compose.override.yaml`, so
`make up`, `make status`, `make backup` and the rest keep working.

With no `*.yaml` here, startup is exactly the template's. See
[docs/EXTENSIONS.md](../docs/EXTENSIONS.md) for the contract and an example.
