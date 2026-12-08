---
order: 2
---

# bundle

This will bundle module into single script.

## Usage

```bash
snowluau bundle [options] <src> <out>
```

## Options

Bundle options are read from the `[bundle]` table of `snowluau.toml`, if it exists. See [Bundle](../bundle/) for the available options.

## Examples

```bash
snowluau bundle src/init.luau bundled.luau
```
