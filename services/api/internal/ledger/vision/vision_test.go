package vision

import "testing"

func TestParseRowsFenced(t *testing.T) {
	raw := "```json\n{\"rows\":[{\"raw_text\":\"1/11 NG 45\",\"business_date\":\"2026-11-01\",\"menu_name\":\"NG\",\"sold\":45,\"produced\":null,\"wasted\":null,\"stockout\":null,\"needs_review\":true}]}\n```"
	rows, err := ParseRows([]byte(raw))
	if err != nil {
		t.Fatal(err)
	}
	if len(rows) != 1 || rows[0].Produced != nil || *rows[0].Sold != 45 || rows[0].Issues == nil {
		t.Fatalf("parse salah: %+v", rows)
	}
}

func TestParseRowsInvalid(t *testing.T) {
	if _, err := ParseRows([]byte("bukan json")); err == nil {
		t.Fatal("JSON tidak valid harus error")
	}
}
