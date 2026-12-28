# C# guests for Wassel

The SDK builds a WebAssembly component for the `wassel:guest/guest@0.1.0`
world. Supply the guest WIT directory, including its `wassel:database`
dependency, and use the Wassel transport adapter to expose WASI HTTP 0.3.

Create a project such as `Example.csproj`:

```xml
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <TargetFramework>net10.0</TargetFramework>
    <Nullable>enable</Nullable>
  </PropertyGroup>
  <Import Project="$(WasselSdk)/Wassel.Guest.props" />
</Project>
```

In the same directory, implement `Guest.Handle`:

```csharp
namespace Wassel;

public static partial class Guest
{
    public static partial Response Handle(Request request) =>
        (request.Method, request.Path) switch
        {
            ("GET", "/hello") => new(200, "text/plain", "Hello!"),
            (_, "/hello") => Response.Error(405),
            _ => Response.Error(404)
        };
}
```

Run the following on Linux x86-64 with `wit-bindgen` 0.64.1 (C# enabled)
on `PATH`. The build script sets `WasselSdk`, generates the bindings, and
publishes the project with NativeAOT LLVM. It uses `curl` and `tar`, plus
`dpkg-deb` or `ar` and `zstd`, to unpack pinned tools locally. Ignore
`.cache/`, `obj/`, and `bin/` in your project.

```sh
/path/to/sdk-dotnet/build-guest.sh Example.csproj /path/to/guest-wit
/path/to/sdk-rust/p3/link.sh bin/guest/Example.wasm Example.wasm
```

The handler receives the method, path without the query string, and UTF-8
body. For JSON responses, pass a source-generated `JsonTypeInfo<T>` to
`Response.Json` so serialization works with trimming. For database access,
use `Sql.Query("SELECT name FROM items WHERE id = $1::integer", id)` with
text parameters. Each row contains nullable strings in column order. The
host must authorize SQL for the plugin. Query errors raise `SqlException`;
uncaught handler exceptions produce an empty HTTP 500 response.
