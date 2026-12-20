// Command namesvc is the kookbox.direct name service, run as an AWS Lambda
// behind CloudFront.
package main

import (
	"bytes"
	"context"
	"encoding/base64"
	"encoding/json"
	"io"
	"log"
	"net/http"
	"os"
	"strings"
	"time"

	"github.com/aws/aws-lambda-go/events"
	"github.com/aws/aws-lambda-go/lambda"
	"github.com/aws/aws-sdk-go-v2/config"
	"github.com/aws/aws-sdk-go-v2/service/dynamodb"
	"github.com/aws/aws-sdk-go-v2/service/route53"
)

func main() {
	log.SetFlags(0)
	cfg, err := config.LoadDefaultConfig(context.Background())
	if err != nil {
		log.Fatal(err)
	}
	s := &service{
		zone:  os.Getenv("ZONE"),
		abuse: os.Getenv("ABUSE_CONTACT"),
		store: &dynamoStore{db: dynamodb.NewFromConfig(cfg), table: os.Getenv("TABLE")},
		dns:   &route53DNS{r53: route53.NewFromConfig(cfg), zoneID: os.Getenv("ZONE_ID")},
		now:   time.Now,
	}
	lambda.Start(newHandler(s, os.Getenv("ORIGIN_SECRET")))
}

func newHandler(s *service, originSecret string) func(context.Context, json.RawMessage) (any, error) {
	h := s.handler()
	return func(ctx context.Context, raw json.RawMessage) (any, error) {
		var sweep struct{ Sweep bool }
		if json.Unmarshal(raw, &sweep) == nil && sweep.Sweep {
			return nil, s.sweep(ctx)
		}
		var req events.LambdaFunctionURLRequest
		if err := json.Unmarshal(raw, &req); err != nil {
			return nil, err
		}
		if req.Headers["x-origin-verify"] != originSecret {
			return events.LambdaFunctionURLResponse{StatusCode: http.StatusForbidden}, nil
		}
		r, err := toHTTP(ctx, req)
		if err != nil {
			return events.LambdaFunctionURLResponse{StatusCode: http.StatusBadRequest}, nil
		}
		w := &response{header: http.Header{}, status: http.StatusOK}
		h.ServeHTTP(w, r)
		headers := map[string]string{}
		for k := range w.header {
			headers[k] = w.header.Get(k)
		}
		return events.LambdaFunctionURLResponse{StatusCode: w.status, Headers: headers, Body: w.body.String()}, nil
	}
}

func toHTTP(ctx context.Context, req events.LambdaFunctionURLRequest) (*http.Request, error) {
	var body io.Reader = strings.NewReader(req.Body)
	if req.IsBase64Encoded {
		body = base64.NewDecoder(base64.StdEncoding, body)
	}
	url := req.RawPath
	if req.RawQueryString != "" {
		url += "?" + req.RawQueryString
	}
	r, err := http.NewRequestWithContext(ctx, req.RequestContext.HTTP.Method, url, body)
	if err != nil {
		return nil, err
	}
	for k, v := range req.Headers {
		r.Header.Set(k, v)
	}
	r.RemoteAddr = req.RequestContext.HTTP.SourceIP
	if v := req.Headers["cloudfront-viewer-address"]; strings.LastIndexByte(v, ':') > 0 {
		r.RemoteAddr = v[:strings.LastIndexByte(v, ':')]
	}
	return r, nil
}

type response struct {
	header http.Header
	body   bytes.Buffer
	status int
}

func (w *response) Header() http.Header         { return w.header }
func (w *response) Write(b []byte) (int, error) { return w.body.Write(b) }
func (w *response) WriteHeader(status int)      { w.status = status }
