package auth

import (
	"encoding/json"
	"os"
	"slices"
	"testing"
)

func TestAvatarsMatchSharedGolden(t *testing.T) {
	b, err := os.ReadFile("../../testdata/avatars.json")
	if err != nil {
		t.Fatal(err)
	}
	var golden struct {
		Icons   []string `json:"icons"`
		Colours []string `json:"colours"`
	}
	if err := json.Unmarshal(b, &golden); err != nil {
		t.Fatal(err)
	}
	if !slices.Equal(golden.Icons, AvatarIcons) || !slices.Equal(golden.Colours, AvatarColours) {
		t.Errorf("testdata/avatars.json differs from AvatarIcons/AvatarColours")
	}
}
