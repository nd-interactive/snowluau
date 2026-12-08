---
order: 4
---

# Bundle

This will bundle each root script, and every module it requires, into a single script.

## Example

Each `[[bundle]]` in `snowluau.toml` is one root script and the file it is bundled into.

```toml
[[process]]
name = "remove_comments"

[[bundle]]
input = "src/client/init.luau"
output = "out/client.luau"

[[bundle]]
input = "src/server/init.luau"
output = "out/server.luau"
options = { unresolved = "warn" }
```

```bash
snowluau bundle
```

The `[[process]]` transformers are applied to each bundled script before it is written.

Modules shared by several bundles are copied into each of them. If any bundle fails, no output is written.

## Fields

| Field | Description |
| --- | --- |
| `input` | The root script. |
| `output` | The file to write the bundle to. It must not be one of the bundled source files or the output of another bundle. |
| `options` | Options of this bundle, below. Optional. |

## Options

Options are set per bundle with `options = { ... }`.

```toml
[[bundle]]
input = "src/init.luau"
output = "out/init.luau"
options = { exclude = ["@lute/", "@std/", "@pkgs/roblox"], unresolved = "warn" }
```

### `exclude`

Requires whose path starts with one of these prefixes are not bundled and are left as `require` calls in the output.

The defaults keep Lute's built-in libraries out of the bundle. When `.luaurc` or `.config.luau` points `@lute` and `@std` at the type definitions in `~/.lute/typedefs`, bundling them would put definition stubs into the output in place of the real libraries.

Setting `exclude` replaces the defaults, so list `"@lute/"` and `"@std/"` again to keep them excluded.

- Type: `array`
- Default: `["@lute/", "@std/"]`

### `unresolved`

What to do with a `require` that cannot be bundled: a path that does not resolve to a file, or a path that is not a string literal, such as `require(name)`. Either way the `require` call is left as it is in the output.

| Value | Behavior |
| --- | --- |
| `"error"` | Stops bundling with an error. |
| `"warn"` | Prints a warning and keeps bundling. |
| `"ignore"` | Keeps bundling silently. |

- Type: `string`
- Default: `"error"`
