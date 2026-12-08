---
order: 2
---

# bundle

Bundles every script listed as `[[bundle]]` in `snowluau.toml`, each into a single script.

## Usage

```bash
snowluau bundle
```

## Examples

`snowluau.toml` must define at least one `[[bundle]]`.
```toml
[[bundle]]
input = "src/client/init.luau"
output = "out/client.luau"

[[bundle]]
input = "src/server/init.luau"
output = "out/server.luau"
```

Writes `out/client.luau` and `out/server.luau`.
```bash
snowluau bundle
```

See [Bundle](../bundle/) for the options of each bundle.
