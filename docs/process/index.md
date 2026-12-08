---
order: 3
---

# Process
This will processes transform rules that defined in `snowluau.toml`

The rules are also applied to the scripts made by [bundle](../bundle/).

## Example
```toml
[[process]]
name = "remove_types"

[[process]]
name = "remove_comments"
options = { keep_directives = false }
```