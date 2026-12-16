package web

import (
	"net/http"
	"net/http/httputil"
	"net/url"
)

// NewDevProxy keeps the public Host and never forwards credentials or upstream cookies.
func NewDevProxy(target *url.URL) http.Handler {
	proxy := &httputil.ReverseProxy{
		Rewrite: func(r *httputil.ProxyRequest) {
			r.SetURL(target)
			r.Out.Host = r.In.Host
			r.SetXForwarded()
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
