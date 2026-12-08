---
order: 1
---

# process

Generates output with the transformer rules defined in snowluau.toml applied.

## Usage

```bash
snowluau process [options] <src> <out>
```

## Options

### `-w, --watch`

Keeps running and processes `<src>` again whenever it changes.

## Examples
`snowluau.toml` must defined before process.
```toml
[[process]]
name = "remove_comments"
options = { keep_directives = false }
```

Outputs transformed mirror into `<out>`.
```bash
snowluau process src out
```

Outputs will transformed when `<src>` filesystem changes.
```bash
snowluau process --watch src out
```