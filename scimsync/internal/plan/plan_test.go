package plan

import "testing"

func TestComputeJoinerLeaverAndReactivation(t *testing.T) {
	dir := []Person{{UID: "asmith", EmployeeNumber: "1001"}, {UID: "jdoe", EmployeeNumber: "1003"}, {UID: "bwong"}}
	hub := []HubUser{
		{ID: "1", UserName: "asmith", ExternalID: "1001", Active: true},
		{ID: "2", UserName: "bwong", ExternalID: "1002", Active: false},
		{ID: "3", UserName: "left", ExternalID: "0999", Active: true},
		{ID: "4", UserName: "svc-local", Active: true}, // not HR-managed: never deleted
	}
	p := Compute(dir, hub)
	if len(p.Create) != 1 || p.Create[0].UID != "jdoe" {
		t.Fatalf("create = %+v, want jdoe", p.Create)
	}
	if len(p.Reactivate) != 1 || p.Reactivate[0].UserName != "bwong" {
		t.Fatalf("reactivate = %+v, want bwong", p.Reactivate)
	}
	if len(p.Delete) != 1 || p.Delete[0].UserName != "left" {
		t.Fatalf("delete = %+v, want left", p.Delete)
	}
	if Compute(dir[:1], hub[:1]).Empty() != true {
		t.Fatal("matching sets should give an empty plan")
	}
}
