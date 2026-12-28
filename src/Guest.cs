using System;
using System.Collections.Generic;
using System.Text.Json;
using System.Text.Json.Serialization.Metadata;
using GuestWorld.wit.Imports.wassel.database;

namespace Wassel;

public readonly record struct Request(string Method, string Path, string Body);

public readonly record struct Response(ushort Status, string ContentType, string Body)
{
    public static Response Json<T>(T value, JsonTypeInfo<T> typeInfo) =>
        new(200, "application/json", JsonSerializer.Serialize(value, typeInfo));

    public static Response Html(string body) => new(200, "text/html; charset=utf-8", body);

    public static Response Error(ushort status) => new(status, "text/plain", "");
}

public static class Sql
{
    /// <summary>Bind positional PostgreSQL text parameters. SQL NULL maps to null.</summary>
    public static IReadOnlyList<IReadOnlyList<string?>> Query(string statement, params List<string> parameters)
    {
        var result = ISqlImports.Query(statement, parameters);
        if (result.IsErr)
            throw new SqlException(result.AsErr);

        return result.AsOk;
    }
}

public sealed class SqlException(string message) : Exception(message);

public static partial class Guest
{
    public static partial Response Handle(Request request);
}
