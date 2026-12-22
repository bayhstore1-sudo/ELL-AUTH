// EllAuth.cs - Drop-in KeyAuth-compatible C# client for your Netlify ELL Auth panel
// Usage:
//   public static api KeyAuthApp = new api(
//       name: "wd",
//       ownerid: "ELLxxxxxxx",
//       version: "1.0"
//   );
//   KeyAuthApp.init();
//   KeyAuthApp.license("ELL-XXXX-XXXX-XXXX");

using System;
using System.Collections.Specialized;
using System.Net;
using System.Security.Principal;
using System.Text;
using System.Text.RegularExpressions;

namespace EllAuth
{
    public class api
    {
        // Replace with your deployed Netlify URL!
        public static string BaseUrl = "https://YOUR-SITE-NAME.netlify.app/api/1.2/";

        public string name, ownerid, version;
        private string sessionid;
        public bool initialized;

        public class response_class
        {
            public bool success { get; set; }
            public string message { get; set; }
        }
        public response_class response = new response_class();

        public api(string name, string ownerid, string version, string path = null)
        {
            this.name = name;
            this.ownerid = ownerid;
            this.version = version;
        }

        private static string GetHwid()
        {
            try { return WindowsIdentity.GetCurrent().User.Value; }
            catch { return Environment.MachineName; }
        }

        private void Post(NameValueCollection values)
        {
            using (var wc = new WebClient())
            {
                byte[] res = wc.UploadValues(BaseUrl, values);
                string json = Encoding.UTF8.GetString(res);
                response.success = Regex.IsMatch(json, "\"success\"\\s*:\\s*true", RegexOptions.IgnoreCase);
                var mMsg = Regex.Match(json, "\"message\"\\s*:\\s*\"([^\"]*)\"");
                response.message = mMsg.Success ? mMsg.Groups[1].Value : "";
                var mSid = Regex.Match(json, "\"sessionid\"\\s*:\\s*\"([^\"]*)\"");
                if (mSid.Success) sessionid = mSid.Groups[1].Value;
            }
        }

        public void init()
        {
            var v = new NameValueCollection
            {
                { "type", "init" },
                { "ver", version },
                { "name", name },
                { "ownerid", ownerid }
            };
            Post(v);
            initialized = response.success;
        }

        public void license(string key)
        {
            if (!initialized) init();
            var v = new NameValueCollection
            {
                { "type", "license" },
                { "key", key },
                { "hwid", GetHwid() },
                { "sessionid", sessionid ?? "" },
                { "name", name },
                { "ownerid", ownerid }
            };
            Post(v);
        }

        public void login(string username, string pass)
        {
            if (!initialized) init();
            var v = new NameValueCollection
            {
                { "type", "login" },
                { "username", username },
                { "pass", pass },
                { "hwid", GetHwid() },
                { "sessionid", sessionid ?? "" },
                { "name", name },
                { "ownerid", ownerid }
            };
            Post(v);
        }

        public void register(string username, string pass, string key)
        {
            if (!initialized) init();
            var v = new NameValueCollection
            {
                { "type", "register" },
                { "username", username },
                { "pass", pass },
                { "key", key },
                { "hwid", GetHwid() },
                { "sessionid", sessionid ?? "" },
                { "name", name },
                { "ownerid", ownerid }
            };
            Post(v);
        }

        public string var(string varid)
        {
            var v = new NameValueCollection
            {
                { "type", "var" },
                { "varid", varid },
                { "sessionid", sessionid ?? "" },
                { "name", name },
                { "ownerid", ownerid }
            };
            Post(v);
            return response.success ? response.message : "";
        }
    }
}

// Drop-in compatibility with existing "using KeyAuth;" projects
namespace KeyAuth
{
    public class api : EllAuth.api
    {
        public api(string name, string ownerid, string version, string path = null)
            : base(name, ownerid, version, path) { }
    }
}
