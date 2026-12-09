package main

import (
	"strings"
	"testing"
)

func TestDecodeDonation(t *testing.T) {
	for _, tc := range []struct{ name, input, amount string }{
		{"canonical", `{"ngo_id":1,"amount":12.5,"donor_name":" Ana "}`, "12.50"},
		{"one cent", `{"ngo_id":1,"amount":0.01,"donor_name":"Ana"}`, "0.01"},
		{"zero", `{"ngo_id":1,"amount":0,"donor_name":"Ana"}`, ""},
		{"negative", `{"ngo_id":1,"amount":-5,"donor_name":"Ana"}`, ""},
		{"precision", `{"ngo_id":1,"amount":0.001,"donor_name":"Ana"}`, ""},
		{"missing ngo", `{"amount":3,"donor_name":"Ana"}`, ""},
		{"extra document", `{"ngo_id":1,"amount":3,"donor_name":"Ana"}{}`, ""},
	} {
		t.Run(tc.name, func(t *testing.T) {
			donation, err := decodeDonation(strings.NewReader(tc.input))
			if tc.amount == "" {
				if err == nil {
					t.Fatal("invalid donation accepted")
				}
				return
			}
			if err != nil || donation.Amount.String() != tc.amount || donation.DonorName != "Ana" {
				t.Fatalf("decoded %+v, error %v", donation, err)
			}
		})
	}
}
