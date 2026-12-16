package web

import (
	"net/http"
	"net/http/httputil"
	"net/url"
)

// NewDevProxy serves the client from a `flutter run -d web-server` instance
// at target, with the same guard as the embedded client. Credentials stay
// on this server: cookies and Authorization are not forwarded, and upstream
// cookies are dropped.
func NewDevProxy(target *url.URL) http.Handler {
	proxy := &httputil.ReverseProxy{
		Rewrite: func(r *httputil.ProxyRequest) {
			r.SetURL(target)
			r.Out.Header.Del("Cookie")
			r.Out.Header.Del("Authorization")
		},
		ModifyResponse: func(resp *http.Response) error {
			resp.Header.Del("Set-Cookie")
			resp.Header.Del("Cross-Origin-Opener-Policy")
			resp.Header.Del("Cross-Origin-Embedder-Policy")
			resp.Header.Del("Cross-Origin-Resource-Policy")
			return nil
		},
	}
	return Guard(proxy)
}
