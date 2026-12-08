# Snowluau
A lute-based transformer/bundler


```bash
snowluau help
```

# Build
```bash
rokit install
lpm install
lute compile cli/init.luau --output snowluau
```

# Install
```bash
rokit add nd-interactive/snowluau@version
rokit install
```

# Example
`snowluau.toml`
```toml
[[process]]
name = "remove_types"
```

```bash
snowluau process --watch src out
```

Bundle root scripts into single scripts:
```toml
[[bundle]]
input = "src/client/init.luau"
output = "out/client.luau"
```

```bash
snowluau bundle
```