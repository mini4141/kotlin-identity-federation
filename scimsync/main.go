// scimsync pushes HR-managed people from OpenDJ into the identity hub over SCIM 2.0.
//
//	scimsync diff   print what would change (exit 0, "no differences" when in sync)
//	scimsync push   apply the changes
package main

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"os"
	"time"

	"go.opentelemetry.io/contrib/instrumentation/net/http/otelhttp"
	"go.opentelemetry.io/otel"
	"go.opentelemetry.io/otel/attribute"
	"go.opentelemetry.io/otel/exporters/otlp/otlpmetric/otlpmetrichttp"
	"go.opentelemetry.io/otel/exporters/otlp/otlptrace/otlptracehttp"
	"go.opentelemetry.io/otel/metric"
	sdkmetric "go.opentelemetry.io/otel/sdk/metric"
	"go.opentelemetry.io/otel/sdk/resource"
	sdktrace "go.opentelemetry.io/otel/sdk/trace"
	semconv "go.opentelemetry.io/otel/semconv/v1.26.0"
	"golang.org/x/oauth2"
	"golang.org/x/oauth2/clientcredentials"

	"github.com/alvie/kotlin-identity-federation/scimsync/internal/directory"
	"github.com/alvie/kotlin-identity-federation/scimsync/internal/plan"
	"github.com/alvie/kotlin-identity-federation/scimsync/internal/scim"
)

const employeesGroup = "employees"

func env(k, def string) string {
	if v := os.Getenv(k); v != "" {
		return v
	}
	return def
}

func main() {
	log := slog.New(slog.NewJSONHandler(os.Stderr, nil))
	if len(os.Args) < 2 || (os.Args[1] != "push" && os.Args[1] != "diff") {
		fmt.Fprintln(os.Stderr, "usage: scimsync push|diff")
		os.Exit(2)
	}
	ctx := context.Background()
	shutdown := setupTelemetry(ctx)
	err := run(ctx, os.Args[1] == "push")
	shutdown()
	if err != nil {
		log.Error("scimsync failed", "error", err)
		os.Exit(1)
	}
}

func run(ctx context.Context, apply bool) error {
	tracer := otel.Tracer("scimsync")
	ctx, span := tracer.Start(ctx, map[bool]string{true: "scimsync.push", false: "scimsync.diff"}[apply])
	defer span.End()
	ops, _ := otel.Meter("scimsync").Int64Counter("scimsync.operations", metric.WithDescription("SCIM changes pushed"))

	hub := env("HUB_URL", "http://localhost:9000")
	cc := clientcredentials.Config{ClientID: "scimsync", ClientSecret: os.Getenv("SCIMSYNC_CLIENT_SECRET"),
		TokenURL: hub + "/oauth2/token", Scopes: []string{"scim"}}
	base := &http.Client{Transport: otelhttp.NewTransport(http.DefaultTransport)} // token call traced too
	httpClient := cc.Client(context.WithValue(ctx, oauth2.HTTPClient, base))
	httpClient.Timeout = 30 * time.Second
	client := &scim.Client{Base: hub + "/scim/v2", HTTP: httpClient}

	people, err := directory.People(env("LDAP_URL", "ldap://localhost:1389"), env("LDAP_BIND_DN", "cn=Directory Manager"),
		os.Getenv("LDAP_PASSWORD"), env("LDAP_BASE", "dc=example,dc=com"))
	if err != nil {
		return err
	}
	users, err := client.Users(ctx)
	if err != nil {
		return err
	}
	p := plan.Compute(people, users)
	fmt.Printf("directory: %d HR-managed people, hub: %d users\n", len(people), len(users))
	if p.Empty() {
		fmt.Println("no differences")
		return nil
	}
	for _, c := range p.Create {
		fmt.Printf("create     %s (employeeNumber %s)\n", c.UID, c.EmployeeNumber)
	}
	for _, r := range p.Reactivate {
		fmt.Printf("reactivate %s\n", r.UserName)
	}
	for _, d := range p.Delete {
		fmt.Printf("delete     %s\n", d.UserName)
	}
	if !apply {
		return nil
	}
	count := func(action string) { ops.Add(ctx, 1, metric.WithAttributes(attribute.String("action", action))) }
	var errs []error
	groupID, err := client.EnsureGroup(ctx, employeesGroup)
	if err != nil {
		return err
	}
	for _, c := range p.Create {
		id, err := client.Create(ctx, c)
		if err == nil {
			err = client.AddMember(ctx, groupID, id)
		}
		errs = append(errs, err)
		count("create")
	}
	for _, r := range p.Reactivate {
		errs = append(errs, client.Reactivate(ctx, r.ID))
		count("reactivate")
	}
	for _, d := range p.Delete {
		errs = append(errs, client.Delete(ctx, d.ID))
		count("delete")
	}
	if err := errors.Join(errs...); err != nil {
		return err
	}
	fmt.Printf("pushed %d change(s)\n", len(p.Create)+len(p.Reactivate)+len(p.Delete))
	return nil
}

// setupTelemetry exports traces and metrics over OTLP/HTTP when OTEL_EXPORTER_OTLP_ENDPOINT is set.
func setupTelemetry(ctx context.Context) func() {
	if os.Getenv("OTEL_EXPORTER_OTLP_ENDPOINT") == "" {
		return func() {}
	}
	res := resource.NewWithAttributes(semconv.SchemaURL, semconv.ServiceName("scimsync"))
	te, err := otlptracehttp.New(ctx)
	if err != nil {
		return func() {}
	}
	me, err := otlpmetrichttp.New(ctx)
	if err != nil {
		return func() {}
	}
	tp := sdktrace.NewTracerProvider(sdktrace.WithBatcher(te), sdktrace.WithResource(res))
	mp := sdkmetric.NewMeterProvider(sdkmetric.WithReader(sdkmetric.NewPeriodicReader(me)), sdkmetric.WithResource(res))
	otel.SetTracerProvider(tp)
	otel.SetMeterProvider(mp)
	return func() {
		c, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		_ = tp.Shutdown(c)
		_ = mp.Shutdown(c)
	}
}
