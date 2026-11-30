package ai

import (
	"context"
	"errors"
	"testing"
)

func TestRuleCategory(t *testing.T) {
	cases := map[string]string{
		"Es Teh Manis": "Minuman", "Kopi Susu": "Minuman", "Jus Alpukat": "Minuman", "Air Mineral": "Minuman",
		"Nasi Goreng": "Makanan", "Ayam Geprek": "Makanan", "Mie Ayam": "Makanan", "Soto Ayam": "Makanan",
		"Gorengan": "Camilan", "Pisang Goreng": "Camilan", "Keripik Singkong": "Camilan",
	}
	for name, want := range cases {
		if got := RuleCategory(name, nil); got != want {
			t.Errorf("%s: %s, harap %s", name, got, want)
		}
	}
	// Mengikuti ejaan kategori yang sudah ada di toko.
	if got := RuleCategory("Es Jeruk", []string{"MINUMAN"}); got != "MINUMAN" {
		t.Errorf("harus memakai kategori yang ada: %s", got)
	}
}

type fakeProvider struct {
	out []byte
	err error
}

func (f fakeProvider) Name() string { return "fake" }
func (f fakeProvider) CompleteJSON(context.Context, string, string) ([]byte, error) {
	return f.out, f.err
}

func TestCategorizeUsesAIAndFallsBack(t *testing.T) {
	a := &Assistant{Provider: fakeProvider{out: []byte("```json\n{\"items\":[{\"menu\":\"bakso urat\",\"category\":\"kuah\"}]}\n```")}}
	got, src := a.Categorize(context.Background(), []string{"Bakso Urat", "Es Teh"}, nil)
	if src != "fake" || got["Bakso Urat"] != "Kuah" || got["Es Teh"] != "Minuman" {
		t.Fatalf("hasil AI: %v (%s)", got, src)
	}
	a = &Assistant{Provider: fakeProvider{out: []byte(`{"items":[{"menu":"Nasi Goreng","category":"Nasi Goreng"}]}`)}}
	got, _ = a.Categorize(context.Background(), []string{"Nasi Goreng"}, nil)
	if got["Nasi Goreng"] != "Makanan" {
		t.Fatalf("kategori tidak boleh menyalin nama menu: %v", got)
	}
	a = &Assistant{Provider: fakeProvider{err: errors.New("down")}}
	got, src = a.Categorize(context.Background(), []string{"Es Teh"}, nil)
	if src != SourceRules || got["Es Teh"] != "Minuman" {
		t.Fatalf("cadangan aturan: %v (%s)", got, src)
	}
}
