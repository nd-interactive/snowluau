---
order: 4
---

# Bundle

This will bundle module into single script.

## Example

```bash
snowluau bundle src/init.luau bundled.luau
```

## Options

Options are set in the `[bundle]` table of `snowluau.toml`. The manifest is optional: without one, the defaults are used.

```toml
[bundle]
exclude = ["@lute/", "@std/", "@pkgs/roblox"]
unresolved = "warn"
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
