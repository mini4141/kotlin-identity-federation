// Package scim is a small SCIM 2.0 client for the hub's /scim/v2 endpoints.
package scim

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"

	"github.com/alvie/kotlin-identity-federation/scimsync/internal/plan"
)

const contentType = "application/scim+json"

var (
	errConflict = errors.New("conflict")
	errNotFound = errors.New("not found")
)

// Client calls the hub with an HTTP client that already adds the OAuth bearer token.
type Client struct {
	Base string
	HTTP *http.Client
}

type user struct {
	Schemas     []string `json:"schemas"`
	ID          string   `json:"id,omitempty"`
	ExternalID  string   `json:"externalId,omitempty"`
	UserName    string   `json:"userName"`
	DisplayName string   `json:"displayName,omitempty"`
	Emails      []email  `json:"emails,omitempty"`
	Active      bool     `json:"active"`
}

type email struct {
	Value   string `json:"value"`
	Primary bool   `json:"primary"`
}

type group struct {
	ID          string `json:"id"`
	DisplayName string `json:"displayName"`
}

type list[T any] struct {
	Resources []T `json:"Resources"`
}

func (c *Client) do(ctx context.Context, method, path string, body, out any) error {
	var r io.Reader
	if body != nil {
		b, _ := json.Marshal(body)
		r = bytes.NewReader(b)
	}
	req, err := http.NewRequestWithContext(ctx, method, c.Base+path, r)
	if err != nil {
		return err
	}
	req.Header.Set("Accept", contentType)
	if body != nil {
		req.Header.Set("Content-Type", contentType)
	}
	resp, err := c.HTTP.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode >= 300 {
		msg, _ := io.ReadAll(resp.Body)
		err := fmt.Errorf("%s %s: %d %s", method, path, resp.StatusCode, msg)
		switch resp.StatusCode {
		case http.StatusConflict:
			return errors.Join(errConflict, err)
		case http.StatusNotFound:
			return errors.Join(errNotFound, err)
		}
		return err
	}
	if out != nil {
		return json.NewDecoder(resp.Body).Decode(out)
	}
	return nil
}

// Users lists every SCIM user of the hub.
func (c *Client) Users(ctx context.Context) ([]plan.HubUser, error) {
	var l list[user]
	if err := c.do(ctx, http.MethodGet, "/Users", nil, &l); err != nil {
		return nil, err
	}
	out := make([]plan.HubUser, 0, len(l.Resources))
	for _, u := range l.Resources {
		out = append(out, plan.HubUser{ID: u.ID, UserName: u.UserName, ExternalID: u.ExternalID, Active: u.Active})
	}
	return out, nil
}

// Create provisions a person and returns the new SCIM id.
func (c *Client) Create(ctx context.Context, p plan.Person) (string, error) {
	in := user{Schemas: []string{"urn:ietf:params:scim:schemas:core:2.0:User"}, ExternalID: p.EmployeeNumber,
		UserName: p.UID, DisplayName: p.DisplayName, Active: true}
	if p.Mail != "" {
		in.Emails = []email{{Value: p.Mail, Primary: true}}
	}
	var out user
	err := c.do(ctx, http.MethodPost, "/Users", in, &out)
	if errors.Is(err, errConflict) { // created by a concurrent run: look it up
		var l list[user]
		if err := c.do(ctx, http.MethodGet, "/Users?filter=userName%20eq%20%22"+p.UID+"%22", nil, &l); err != nil || len(l.Resources) == 0 {
			return "", fmt.Errorf("user %s exists but cannot be read: %v", p.UID, err)
		}
		return l.Resources[0].ID, nil
	}
	return out.ID, err
}

// Reactivate sets active=true with a PatchOp.
func (c *Client) Reactivate(ctx context.Context, id string) error {
	return c.do(ctx, http.MethodPatch, "/Users/"+id, patch("replace", "active", true), nil)
}

// Delete removes a user; a user that is already gone counts as deleted.
func (c *Client) Delete(ctx context.Context, id string) error {
	if err := c.do(ctx, http.MethodDelete, "/Users/"+id, nil, nil); err != nil && !errors.Is(err, errNotFound) {
		return err
	}
	return nil
}

// EnsureGroup returns the id of the group with this name, creating it when missing.
func (c *Client) EnsureGroup(ctx context.Context, name string) (string, error) {
	var l list[group]
	if err := c.do(ctx, http.MethodGet, "/Groups", nil, &l); err != nil {
		return "", err
	}
	for _, g := range l.Resources {
		if g.DisplayName == name {
			return g.ID, nil
		}
	}
	var g group
	err := c.do(ctx, http.MethodPost, "/Groups",
		map[string]any{"schemas": []string{"urn:ietf:params:scim:schemas:core:2.0:Group"}, "displayName": name}, &g)
	return g.ID, err
}

// AddMember adds a user to a group.
func (c *Client) AddMember(ctx context.Context, groupID, userID string) error {
	return c.do(ctx, http.MethodPatch, "/Groups/"+groupID, patch("add", "members", []map[string]string{{"value": userID}}), nil)
}

func patch(op, path string, value any) map[string]any {
	return map[string]any{
		"schemas":    []string{"urn:ietf:params:scim:api:messages:2.0:PatchOp"},
		"Operations": []map[string]any{{"op": op, "path": path, "value": value}},
	}
}
