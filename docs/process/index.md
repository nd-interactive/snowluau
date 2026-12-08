---
order: 3
---

# Process
This will processes transform rules that defined in `snowluau.toml`

## Example
```toml
[[process]]
name = "remove_types"

[[process]]
name = "remove_comments"
options = { keep_directives = false }
```