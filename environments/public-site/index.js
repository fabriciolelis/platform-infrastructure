// Viewer request: a directory path is served by its index.html, as on GitHub
// Pages. "/seasons/2024/" reads "/seasons/2024/index.html"; "/seasons/2024",
// without the slash, is redirected to "/seasons/2024/" so that relative links
// on the page resolve against the directory.
function handler(event) {
  var request = event.request;
  var uri = request.uri;

  if (uri.endsWith("/")) {
    request.uri = uri + "index.html";
    return request;
  }

  var last = uri.substring(uri.lastIndexOf("/") + 1);
  if (last.indexOf(".") === -1) {
    return {
      statusCode: 301,
      statusDescription: "Moved Permanently",
      headers: { location: { value: uri + "/" } },
    };
  }

  return request;
}
