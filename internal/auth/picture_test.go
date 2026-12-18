package auth

import (
	"bytes"
	"encoding/base64"
	"encoding/json"
	"errors"
	"image"
	"image/color"
	"image/jpeg"
	"image/png"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"slices"
	"testing"

	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/store"
)

func testImage(t *testing.T, w, h int, alpha uint8, enc func(*bytes.Buffer, image.Image) error) []byte {
	t.Helper()
	img := image.NewNRGBA(image.Rect(0, 0, w, h))
	for y := range h {
		for x := range w {
			img.Set(x, y, color.NRGBA{R: uint8(x), G: uint8(y), B: 90, A: alpha})
		}
	}
	var b bytes.Buffer
	if err := enc(&b, img); err != nil {
		t.Fatal(err)
	}
	return b.Bytes()
}

func pngOf(b *bytes.Buffer, i image.Image) error  { return png.Encode(b, i) }
func jpegOf(b *bytes.Buffer, i image.Image) error { return jpeg.Encode(b, i, nil) }

func withExif(t *testing.T, j []byte, secret string) []byte {
	t.Helper()
	payload := append([]byte("Exif\x00\x00"), secret...)
	seg := []byte{0xFF, 0xE1, byte((len(payload) + 2) >> 8), byte(len(payload) + 2)}
	return slices.Concat(j[:2], seg, payload, j[2:])
}

func decoded(t *testing.T, data []byte) (image.Image, string) {
	t.Helper()
	img, format, err := image.Decode(bytes.NewReader(data))
	if err != nil {
		t.Fatal(err)
	}
	return img, format
}

func TestProcessPicture(t *testing.T) {
	photo := withExif(t, testImage(t, 400, 300, 255, jpegOf), "GPS 51.5N 0.1W")
	out, mime, err := processPicture(photo)
	if err != nil || mime != "image/jpeg" {
		t.Fatalf("photo: %q %v", mime, err)
	}
	if img, format := decoded(t, out); format != "jpeg" || img.Bounds().Dx() != pictureSize || img.Bounds().Dy() != pictureSize {
		t.Fatalf("photo became %s %v", format, img.Bounds())
	}
	if bytes.Contains(out, []byte("GPS 51.5N")) || bytes.Contains(out, []byte("Exif")) {
		t.Fatal("metadata survived re-encoding")
	}

	out, mime, err = processPicture(testImage(t, 64, 200, 128, pngOf))
	if err != nil || mime != "image/png" {
		t.Fatalf("translucent: %q %v", mime, err)
	}
	if img, _ := decoded(t, out); img.Bounds().Dx() != pictureSize || img.Bounds().Dy() != pictureSize {
		t.Fatalf("translucent became %v", img.Bounds())
	}

	huge := testImage(t, 1, 1, 255, pngOf)
	copy(huge[16:24], []byte{0, 0, 0x4e, 0x20, 0, 0, 0x4e, 0x20})
	for name, data := range map[string][]byte{
		"empty":     nil,
		"svg":       []byte(`<svg xmlns="http://www.w3.org/2000/svg"><script>alert(1)</script></svg>`),
		"html":      []byte("<!doctype html><img src=x>"),
		"truncated": testImage(t, 50, 50, 255, pngOf)[:60],
		"huge":      huge,
		"oversize":  make([]byte, maxPictureBytes+1),
	} {
		if _, _, err := processPicture(data); !errors.Is(err, ErrInvalid) {
			t.Errorf("%s accepted: %v", name, err)
		}
	}
}

func TestPictureLifecycle(t *testing.T) {
	f := newFixture(t)
	var changed []string
	defer f.svc.OnProfileChange(func(u string) { changed = append(changed, u) })()
	owner, _ := f.owner()
	lee, cookie := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	if _, err := f.svc.UpdateProfile(t.Context(), lee, ProfileChange{Avatar: ptr("bolt:teal")}); err != nil {
		t.Fatal(err)
	}

	body, _ := json.Marshal(map[string][]byte{"data": testImage(t, 300, 200, 255, pngOf)})
	rec := f.do(http.MethodPost, "/api/me/picture", cookie, string(body))
	if rec.Code != http.StatusOK {
		t.Fatalf("upload %d %s", rec.Code, rec.Body)
	}
	var got struct{ Avatar string }
	_ = json.Unmarshal(rec.Body.Bytes(), &got)
	hash, fallback, ok := splitPicture(got.Avatar)
	if !ok || len(hash) != 16 || fallback != "bolt:teal" || f.svc.Access().Avatar(lee.UserID) != got.Avatar {
		t.Fatalf("avatar %q, cached %q", got.Avatar, f.svc.Access().Avatar(lee.UserID))
	}

	req := httptest.NewRequest(http.MethodGet, "/avatar/"+hash, nil)
	req.SetPathValue("hash", hash)
	served := httptest.NewRecorder()
	f.svc.PictureHandler().ServeHTTP(served, req)
	if served.Code != http.StatusOK || served.Header().Get("Content-Type") != "image/jpeg" ||
		served.Header().Get("Cache-Control") != "private, no-cache" || served.Header().Get("ETag") != `"`+hash+`"` {
		t.Fatalf("serve %d %v", served.Code, served.Header())
	}
	if img, _ := decoded(t, served.Body.Bytes()); img.Bounds().Dx() != pictureSize {
		t.Fatalf("served %v", img.Bounds())
	}
	again := httptest.NewRequest(http.MethodGet, "/avatar/"+hash, nil)
	again.SetPathValue("hash", hash)
	again.Header.Set("If-None-Match", `"`+hash+`"`)
	unchanged := httptest.NewRecorder()
	f.svc.PictureHandler().ServeHTTP(unchanged, again)
	if unchanged.Code != http.StatusNotModified {
		t.Fatalf("revalidation %d", unchanged.Code)
	}

	if _, err := f.svc.UpdateProfile(t.Context(), lee, ProfileChange{Avatar: ptr("star:pink")}); err != nil {
		t.Fatal(err)
	}
	if me, _ := f.svc.Me(t.Context(), lee); *me.Avatar != pictureAvatar(hash, "star:pink") {
		t.Fatalf("icon change dropped the picture: %q", *me.Avatar)
	}

	_, moCookie := f.join(f.invite(owner, f.room, rules.RoleModerator), "Mo")
	if _, err := f.svc.RemovePicture(t.Context(), lee, f.room, owner.UserID); !errors.Is(err, ErrForbidden) {
		t.Fatalf("listener removed the owner's picture: %v", err)
	}
	rec = f.do(http.MethodDelete, "/api/rooms/main/members/"+lee.UserID+"/picture", moCookie, "")
	if rec.Code != http.StatusOK {
		t.Fatalf("moderator removal %d %s", rec.Code, rec.Body)
	}
	if a := f.svc.Access().Avatar(lee.UserID); a != "star:pink" {
		t.Fatalf("after removal %q", a)
	}
	gone := httptest.NewRecorder()
	f.svc.PictureHandler().ServeHTTP(gone, req)
	if gone.Code != http.StatusNotFound {
		t.Fatalf("removed picture still served: %d", gone.Code)
	}
	if _, err := f.svc.RemovePicture(t.Context(), lee, 0, lee.UserID); !errors.Is(err, ErrNotFound) {
		t.Fatalf("second removal: %v", err)
	}
	if n := len(changed); n != 4 || changed[n-1] != lee.UserID {
		t.Fatalf("notified %v", changed)
	}
	var audits int
	if err := f.st.DB.QueryRowContext(t.Context(), `SELECT count(*) FROM auth_events WHERE kind IN ('picture_changed', 'picture_removed')`).Scan(&audits); err != nil || audits != 2 {
		t.Fatalf("picture audits %d %v", audits, err)
	}
}

func TestPictureRejectsDisplaysAndBadUploads(t *testing.T) {
	f := newFixture(t)
	owner, cookie := f.owner()
	d, _ := f.display(owner, f.room)
	if _, err := f.svc.SetPicture(t.Context(), d, testImage(t, 10, 10, 255, pngOf)); !errors.Is(err, ErrForbidden) {
		t.Fatalf("display set a picture: %v", err)
	}
	body, _ := json.Marshal(map[string]string{"data": base64.StdEncoding.EncodeToString([]byte("GIF89a not really"))})
	if rec := f.do(http.MethodPost, "/api/me/picture", cookie, string(body)); rec.Code != http.StatusBadRequest {
		t.Fatalf("bad image %d", rec.Code)
	}
	if me, _ := f.svc.Me(t.Context(), owner); me.Avatar != nil {
		t.Fatalf("bad upload changed the avatar: %q", *me.Avatar)
	}
}

func TestPictureIsInBackups(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	avatar, err := f.svc.SetPicture(t.Context(), owner, testImage(t, 40, 40, 255, jpegOf))
	if err != nil {
		t.Fatal(err)
	}
	dest := filepath.Join(t.TempDir(), "backup.db")
	if err := f.st.Backup(t.Context(), dest); err != nil {
		t.Fatal(err)
	}
	restored, err := store.Open(t.Context(), dest)
	if err != nil {
		t.Fatal(err)
	}
	defer restored.Close()
	hash, _, _ := splitPicture(avatar)
	if row, err := restored.GetPictureByHash(t.Context(), hash); err != nil || len(row.Data) == 0 {
		t.Fatalf("backup lacks the picture: %v", err)
	}
}

func TestModeratorsOnlyRemovePicturesInTheirRoom(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	mo, _ := f.join(f.invite(owner, f.room, rules.RoleModerator), "Mo")
	ola, _ := f.join(f.invite(owner, f.other, rules.RoleListener), "Ola")
	if _, err := f.svc.SetPicture(t.Context(), ola, testImage(t, 20, 20, 255, pngOf)); err != nil {
		t.Fatal(err)
	}
	if _, err := f.svc.RemovePicture(t.Context(), mo, f.room, ola.UserID); !errors.Is(err, ErrNotFound) {
		t.Fatalf("moderator removed a picture from another room's member: %v", err)
	}
	if _, _, ok := splitPicture(f.svc.Access().Avatar(ola.UserID)); !ok {
		t.Fatal("picture gone")
	}
}

func TestRedeemingWithAnIconKeepsThePicture(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	lee, _ := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	avatar, err := f.svc.SetPicture(t.Context(), lee, testImage(t, 20, 20, 255, pngOf))
	if err != nil {
		t.Fatal(err)
	}
	hash, _, _ := splitPicture(avatar)
	if _, err := f.svc.Redeem(t.Context(), Redemption{Token: f.invite(owner, f.other, rules.RoleListener), Existing: &lee, Avatar: "star:pink"}); err != nil {
		t.Fatal(err)
	}
	want := pictureAvatar(hash, "star:pink")
	if me, _ := f.svc.Me(t.Context(), lee); *me.Avatar != want || f.svc.Access().Avatar(lee.UserID) != want {
		t.Fatalf("avatar %q cached %q", *me.Avatar, f.svc.Access().Avatar(lee.UserID))
	}
}
