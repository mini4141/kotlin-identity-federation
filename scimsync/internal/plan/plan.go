// Package plan computes what the hub needs so that it matches the HR-managed people in OpenDJ.
package plan

import (
	"sort"
	"strings"
)

// Person is an HR-managed directory entry (it has an employeeNumber).
type Person struct {
	UID, DisplayName, Mail, EmployeeNumber string
}

// HubUser is the part of a SCIM user the plan needs.
type HubUser struct {
	ID, UserName, ExternalID string
	Active                   bool
}

// Plan lists SCIM changes. Only hub users with an externalId (created by this tool) are ever deleted.
type Plan struct {
	Create     []Person
	Reactivate []HubUser
	Delete     []HubUser
}

// Empty is true when the hub already matches the directory.
func (p Plan) Empty() bool { return len(p.Create)+len(p.Reactivate)+len(p.Delete) == 0 }

// Compute compares the directory with the hub.
func Compute(dir []Person, hub []HubUser) Plan {
	inHub := map[string]HubUser{}
	for _, u := range hub {
		inHub[strings.ToLower(u.UserName)] = u
	}
	inDir := map[string]bool{}
	var p Plan
	for _, d := range dir {
		key := strings.ToLower(d.UID)
		inDir[key] = true
		u, ok := inHub[key]
		switch {
		case !ok:
			p.Create = append(p.Create, d)
		case !u.Active:
			p.Reactivate = append(p.Reactivate, u)
		}
	}
	for _, u := range hub {
		if u.ExternalID != "" && !inDir[strings.ToLower(u.UserName)] {
			p.Delete = append(p.Delete, u)
		}
	}
	sort.Slice(p.Create, func(i, j int) bool { return p.Create[i].UID < p.Create[j].UID })
	sort.Slice(p.Delete, func(i, j int) bool { return p.Delete[i].UserName < p.Delete[j].UserName })
	return p
}
