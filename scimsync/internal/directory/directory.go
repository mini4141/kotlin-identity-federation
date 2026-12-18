// Package directory reads HR-managed people from OpenDJ.
package directory

import (
	"fmt"

	"github.com/go-ldap/ldap/v3"

	"github.com/alvie/kotlin-identity-federation/scimsync/internal/plan"
)

// People returns every entry under ou=people that carries an employeeNumber.
func People(url, bindDN, password, base string) ([]plan.Person, error) {
	conn, err := ldap.DialURL(url)
	if err != nil {
		return nil, fmt.Errorf("dial %s: %w", url, err)
	}
	defer conn.Close()
	if err := conn.Bind(bindDN, password); err != nil {
		return nil, fmt.Errorf("bind: %w", err)
	}
	res, err := conn.Search(ldap.NewSearchRequest("ou=people,"+base, ldap.ScopeSingleLevel, ldap.NeverDerefAliases,
		0, 0, false, "(employeeNumber=*)", []string{"uid", "cn", "mail", "employeeNumber"}, nil))
	if err != nil {
		return nil, fmt.Errorf("search: %w", err)
	}
	people := make([]plan.Person, 0, len(res.Entries))
	for _, e := range res.Entries {
		people = append(people, plan.Person{
			UID: e.GetAttributeValue("uid"), DisplayName: e.GetAttributeValue("cn"),
			Mail: e.GetAttributeValue("mail"), EmployeeNumber: e.GetAttributeValue("employeeNumber"),
		})
	}
	return people, nil
}
