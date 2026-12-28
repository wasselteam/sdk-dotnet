using Wassel;

namespace GuestWorld.wit.Exports.wassel.guest;

internal sealed class ApplicationExportsImpl : IApplicationExports
{
    public static IApplicationExports.Response Handle(string method, string path, string body)
    {
        try
        {
            int query = path.IndexOf('?');
            var request = new Request(method, query < 0 ? path : path[..query], body);
            var response = Guest.Handle(request);
            return new(response.Status, response.ContentType, response.Body);
        }
        catch (System.Exception)
        {
            // A database or handler failure must not cross the unmanaged boundary
            // or leak the host's diagnostic message in an HTTP response.
            return new(500, "text/plain", "");
        }
    }
}
