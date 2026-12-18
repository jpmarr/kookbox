package auth

import (
	"database/sql"
	"slices"
	"strings"
)

// AvatarIcons are the icon keys an avatar may use.
var AvatarIcons = []string{
	"music_note", "headphones", "album", "piano", "mic", "radio", "speaker", "queue_music",
	"star", "favorite", "bolt", "local_fire_department", "pets", "rocket_launch", "nightlife", "celebration",
}

// AvatarColours are the colour keys an avatar may use.
var AvatarColours = []string{"red", "orange", "amber", "green", "teal", "blue", "indigo", "pink"}

func validAvatar(s string) bool {
	icon, colour, ok := strings.Cut(s, ":")
	return ok && slices.Contains(AvatarIcons, icon) && slices.Contains(AvatarColours, colour)
}

func avatarJSON(v sql.NullString) *string {
	if !v.Valid {
		return nil
	}
	return &v.String
}

const picturePrefix = "pic:"

// splitPicture reads a "pic:<hash>[:<icon>:<colour>]" key.
func splitPicture(s string) (hash, fallback string, ok bool) {
	rest, ok := strings.CutPrefix(s, picturePrefix)
	if !ok {
		return "", "", false
	}
	hash, fallback, _ = strings.Cut(rest, ":")
	return hash, fallback, hash != ""
}

func pictureAvatar(hash, fallback string) string {
	if fallback == "" {
		return picturePrefix + hash
	}
	return picturePrefix + hash + ":" + fallback
}

// iconAvatar is the icon part of any avatar key.
func iconAvatar(s string) string {
	if _, fallback, ok := splitPicture(s); ok {
		return fallback
	}
	return s
}
