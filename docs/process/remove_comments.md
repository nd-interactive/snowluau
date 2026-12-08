# Remove Comments

Removes comments. A line left empty by the removal is removed too.

## Example

```luau
--!strict
-- Adds two numbers.
@native
local function add(a, b) -- fast path
	return a --[[ left ]] + b
end
```

into

```luau
--!strict
@native
local function add(a, b)
	return a + b
end
```

## Options

### `keep_directives`

Keeps `--!` directives such as `--!strict`, `--!native` and `--!optimize 2`.

- Type: `boolean`
- Default: `true`

### `keep_attributes`

Keeps function attributes such as `@native`, `@checked` and `@deprecated`. Set it to `false` to remove them along with the comments.

- Type: `boolean`
- Default: `true`

```toml
[[process]]
name = "remove_comments"
options = { keep_directives = false, keep_attributes = false }
```
