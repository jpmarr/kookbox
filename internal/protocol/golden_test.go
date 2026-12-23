package protocol

import (
	"bytes"
	"flag"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"

	"google.golang.org/protobuf/encoding/protowire"
	"google.golang.org/protobuf/proto"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
)

var update = flag.Bool("update", false, "rewrite the golden fixtures")

const (
	goldenDir = "../../testdata/protocol"
	bigInt    = int64(9007199254740993)
	atMs      = int64(1797427200123)
)

func entry(id, user string, n int) *kookboxv1.QueueEntry {
	e := &kookboxv1.QueueEntry{
		Id: id,
		Track: &kookboxv1.Track{
			Ref:        &kookboxv1.TrackRef{Source: "local", Id: "t-" + id},
			Title:      "Jóga 🎵 " + id,
			Artist:     "Björk",
			Album:      "Homogenic",
			DurationMs: uint32(305000 + n),
			ArtUrl:     "/art/" + id,
		},
		RequestedByUserId: user,
	}
	if user != "" {
		e.RequestedByAvatar = proto.String("music_note:teal")
		e.Dedication = "für dich"
		e.DedicatedToUserId = "u-bob"
		bob := "Bøb"
		e.DedicatedToName = &bob
		e.DedicatedToAvatar = proto.String("bolt:amber")
		e.Locked = true
		e.NonAutoplay = true
	}
	return e
}

func command(c *kookboxv1.Command) *kookboxv1.Envelope {
	return &kookboxv1.Envelope{Protocol: Version, Body: &kookboxv1.Envelope_Command{Command: c}}
}

func result(r *kookboxv1.Result) *kookboxv1.Envelope {
	return &kookboxv1.Envelope{Protocol: Version, Body: &kookboxv1.Envelope_Result{Result: r}}
}

func event(e *kookboxv1.Event) *kookboxv1.Envelope {
	return &kookboxv1.Envelope{Protocol: Version, Body: &kookboxv1.Envelope_Event{Event: e}}
}

func roomEvent(seq uint64) *kookboxv1.Event {
	return &kookboxv1.Event{RoomId: "room-1", Seq: seq, AtUnixMs: atMs}
}

func goldens() map[string]*kookboxv1.Envelope {
	snap := roomEvent(uint64(bigInt))
	snap.Body = &kookboxv1.Event_Snapshot{Snapshot: &kookboxv1.Snapshot{
		Epoch:                         "ep-ä",
		NowPlaying:                    entry("e1", "u-1", 1),
		NowPlayingStartsAtStreamPosMs: proto.Uint64(183000),
		NowPlayingMyRating:            proto.Uint32(0),
		Queue:                         []*kookboxv1.QueueEntry{entry("e2", "u-2", 2), entry("e3", "", 3)},
	}}

	idle := roomEvent(11)
	idle.Body = &kookboxv1.Event_Snapshot{Snapshot: &kookboxv1.Snapshot{
		Epoch: "ep-ä",
		Idle: &kookboxv1.IdleBoundary{
			AtStreamPosMs: uint64(bigInt),
			Ending: &kookboxv1.TrackEnding{EntryId: "e1", Reason: kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_SKIPPED,
				ByUserId: "u-1", ByName: "Amy", ElapsedMs: proto.Uint32(12000)},
			Entry:    entry("e1", "u-1", 1),
			Progress: &kookboxv1.Progress{AtStreamPosMs: 183000, ElapsedMs: 5000, AtUnixMs: bigInt},
		},
	}}

	tc := roomEvent(7)
	tc.Body = &kookboxv1.Event_TrackChanged{TrackChanged: &kookboxv1.TrackChanged{
		Entry:               entry("e2", "u-2", 2),
		StartsAtStreamPosMs: proto.Uint64(uint64(bigInt)),
		MyRating:            proto.Uint32(3),
	}}

	tcFiller := roomEvent(8)
	tcFiller.Body = &kookboxv1.Event_TrackChanged{TrackChanged: &kookboxv1.TrackChanged{Entry: entry("e3", "", 3)}}

	qc := roomEvent(9)
	qc.Body = &kookboxv1.Event_QueueChanged{QueueChanged: &kookboxv1.QueueChanged{
		Reason:   kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_REQUESTED,
		ByUserId: "u-1",
		Ops: []*kookboxv1.QueueOp{
			{Op: &kookboxv1.QueueOp_Insert{Insert: &kookboxv1.QueueInsert{Index: 1, Entry: entry("e4", "u-1", 4)}}},
			{Op: &kookboxv1.QueueOp_Remove{Remove: &kookboxv1.QueueRemove{EntryId: "e9"}}},
			{Op: &kookboxv1.QueueOp_Move{Move: &kookboxv1.QueueMove{EntryId: "e3", ToIndex: 2}}},
			{Op: &kookboxv1.QueueOp_Update{Update: &kookboxv1.QueueUpdate{Entry: entry("e2", "u-2", 2)}}},
		},
	}}

	banned := roomEvent(10)
	banned.Body = &kookboxv1.Event_Banned{Banned: &kookboxv1.Banned{Ban: &kookboxv1.BanInfo{
		Target:      &kookboxv1.BanTarget{Target: &kookboxv1.BanTarget_UserId{UserId: "u-2"}},
		UntilUnixMs: proto.Int64(bigInt),
		ByUserId:    "u-1",
	}}}

	progress := &kookboxv1.Event{RoomId: "room-1", AtUnixMs: atMs}
	progress.Body = &kookboxv1.Event_ProgressChanged{ProgressChanged: &kookboxv1.ProgressChanged{
		EntryId:  "e2",
		Progress: &kookboxv1.Progress{AtStreamPosMs: uint64(bigInt), ElapsedMs: 4294967295, Running: true, AtUnixMs: 1797000000000},
	}}

	window := &kookboxv1.Event{RoomId: "room-1", AtUnixMs: atMs}
	window.Body = &kookboxv1.Event_PolicyWindow{PolicyWindow: &kookboxv1.PolicyWindow{Windows: []*kookboxv1.PermissionWindow{
		{
			Permission: "request_track", Limited: true, Limit: 2, WindowMinutes: 60,
			ResetsAtUnixMs: proto.Int64(atMs), NextChangeAtUnixMs: proto.Int64(bigInt), RetryAtUnixMs: proto.Int64(atMs),
		},
		{Permission: "skip", Allowed: true},
	}}}

	themeChanged := roomEvent(12)
	themeChanged.Body = &kookboxv1.Event_ThemeChanged{ThemeChanged: &kookboxv1.ThemeChanged{Theme: &kookboxv1.ResolvedTheme{
		SkinId: "neo-gel",
		Tokens: map[string]*kookboxv1.TokenValue{
			"bg.artTint":   {Value: &kookboxv1.TokenValue_Flag{Flag: true}},
			"brightness":   {Value: &kookboxv1.TokenValue_Choice{Choice: "dark"}},
			"color.accent": {Value: &kookboxv1.TokenValue_Color{Color: "#FFFF8800"}},
			"gel.gloss":    {Value: &kookboxv1.TokenValue_Number{Number: 0.75}},
		},
		Fx:            []string{"glow", "snow"},
		ActiveEventId: "christmas",
		LibraryLimit:  &kookboxv1.LibraryLimit{EventName: "Christmas", OnlyTags: []string{"christmas"}, NeverTags: []string{"loud"}, LibrarySearchOnly: true},
	}}}

	return map[string]*kookboxv1.Envelope{
		"event_policy_window": event(window),
		"command_join_room_policy_windows": command(&kookboxv1.Command{Id: "c6", Kind: &kookboxv1.Command_JoinRoom{
			JoinRoom: &kookboxv1.JoinRoom{RoomId: "room-1", PolicyWindows: true},
		}}),
		"command_set_policy": command(&kookboxv1.Command{Id: "c7", Kind: &kookboxv1.Command_SetPolicy{SetPolicy: &kookboxv1.SetPolicy{
			Permission: "request_track",
			Scope:      &kookboxv1.SetPolicy_Role{Role: "listener"},
			Change: &kookboxv1.SetPolicy_Spec{Spec: &kookboxv1.PolicySpec{Rules: []*kookboxv1.PolicyRule{
				{
					Days:       []kookboxv1.Weekday{kookboxv1.Weekday_WEEKDAY_MONDAY, kookboxv1.Weekday_WEEKDAY_FRIDAY},
					FromMinute: proto.Uint32(0), ToMinute: proto.Uint32(1050),
					QuotaCount: proto.Uint32(2), QuotaWindowMinutes: proto.Uint32(60),
				},
				{Deny: true},
			}}},
		}}}),
		"command_set_policy_legacy": command(&kookboxv1.Command{Id: "c8", Kind: &kookboxv1.Command_SetPolicy{SetPolicy: &kookboxv1.SetPolicy{
			Permission: "skip",
			Scope:      &kookboxv1.SetPolicy_UserId{UserId: "u-2"},
			Change:     &kookboxv1.SetPolicy_Legacy{Legacy: "Mon-Fri;08:00-17:30;allow,2,60|;;disallow"},
		}}}),
		"command_set_room_time_zone": command(&kookboxv1.Command{Id: "c9", Kind: &kookboxv1.Command_SetRoomTimeZone{
			SetRoomTimeZone: &kookboxv1.SetRoomTimeZone{TimeZone: "Europe/London"},
		}}),
		"command_ban_track": command(&kookboxv1.Command{Id: "c5", Kind: &kookboxv1.Command_Ban{Ban: &kookboxv1.Ban{
			Target:      &kookboxv1.BanTarget{Target: &kookboxv1.BanTarget_Track{Track: &kookboxv1.TrackRef{Source: "local", Id: "t-42"}}},
			UntilUnixMs: proto.Int64(atMs),
		}}}),
		"command_update_room_theme": command(&kookboxv1.Command{Id: "c10", Kind: &kookboxv1.Command_UpdateRoomTheme{
			UpdateRoomTheme: &kookboxv1.UpdateRoomTheme{SkinId: "neo-gel", TokensJson: `{"color.accent":"#FF8800"}`},
		}}),
		"event_theme_changed":    event(themeChanged),
		"event_banned":           event(banned),
		"event_progress_changed": event(progress),
		"event_my_rating": event(&kookboxv1.Event{RoomId: "room-1", AtUnixMs: atMs, Body: &kookboxv1.Event_MyRating{MyRating: &kookboxv1.MyRating{
			EntryId: "e2", Track: &kookboxv1.TrackRef{Source: "local", Id: "t-42"}, Stars: proto.Uint32(2),
		}}}),
		"command_join_room": command(&kookboxv1.Command{Id: "c1", Kind: &kookboxv1.Command_JoinRoom{
			JoinRoom: &kookboxv1.JoinRoom{RoomId: "room-1", Epoch: "ep-ä", LastSeq: uint64(bigInt)},
		}}),
		"command_request_track": command(&kookboxv1.Command{Id: "c2", Kind: &kookboxv1.Command_Request{
			Request: &kookboxv1.Request{
				Dedication:        "für dich 🎵",
				Locked:            true,
				NonAutoplay:       true,
				DedicatedToUserId: "u-bob",
				Target:            &kookboxv1.Request_Track{Track: &kookboxv1.TrackRef{Source: "local", Id: "t-42"}},
			},
		}}),
		"command_clear_dedication": command(&kookboxv1.Command{Id: "c9", Kind: &kookboxv1.Command_ClearDedication{
			ClearDedication: &kookboxv1.ClearDedication{EntryId: "e-7"},
		}}),
		"command_request_album": command(&kookboxv1.Command{Id: "c3", Kind: &kookboxv1.Command_Request{
			Request: &kookboxv1.Request{
				Target: &kookboxv1.Request_Album{Album: &kookboxv1.AlbumRef{Source: "subsonic", Id: "al-7"}},
			},
		}}),
		"command_search": command(&kookboxv1.Command{Id: "c4", Kind: &kookboxv1.Command_Search{
			Search: &kookboxv1.Search{Query: "Björk", Page: 2, PageSize: 50},
		}}),
		"command_search_merged": command(&kookboxv1.Command{Id: "c5", Kind: &kookboxv1.Command_Search{
			Search: &kookboxv1.Search{Merged: true, Filter: kookboxv1.SearchFilter_SEARCH_FILTER_RECENTLY_ADDED},
		}}),
		"result_ok_search_merged": result(&kookboxv1.Result{CommandId: "c5", Outcome: &kookboxv1.Result_Search{
			Search: &kookboxv1.SearchResult{Groups: []*kookboxv1.SearchGroup{
				{Source: "library", Label: "Library", Status: kookboxv1.SearchGroupStatus_SEARCH_GROUP_STATUS_OK, Tracks: []*kookboxv1.Track{
					{Ref: &kookboxv1.TrackRef{Source: "local", Id: "1"}, Title: "Jóga", AlsoOn: []string{"Spotify"}},
				}},
				{Source: "spotify", Label: "Spotify", More: true, Status: kookboxv1.SearchGroupStatus_SEARCH_GROUP_STATUS_UNAVAILABLE, Detail: "resting"},
			}},
		}}),
		"command_browse": command(&kookboxv1.Command{Id: "c11", Kind: &kookboxv1.Command_Browse{
			Browse: &kookboxv1.Browse{Node: &kookboxv1.BrowseNode{Kind: kookboxv1.BrowseKind_BROWSE_KIND_ARTIST, Id: "42"}, Offset: 100, Limit: 50,
				Filter: kookboxv1.SearchFilter_SEARCH_FILTER_RECENTLY_ADDED},
		}}),
		"command_browse_seek": command(&kookboxv1.Command{Id: "c12", Kind: &kookboxv1.Command_Browse{Browse: &kookboxv1.Browse{Seek: "Bjö"}}}),
		"result_ok_browse": result(&kookboxv1.Result{CommandId: "c11", Outcome: &kookboxv1.Result_Browse{
			Browse: &kookboxv1.BrowseResult{
				Nodes: []*kookboxv1.LibraryNode{
					{Ref: &kookboxv1.BrowseNode{Kind: kookboxv1.BrowseKind_BROWSE_KIND_LOOSE, Id: "42"}, Title: "Other tracks", NewestAddedUnixMs: bigInt},
					{Ref: &kookboxv1.BrowseNode{Kind: kookboxv1.BrowseKind_BROWSE_KIND_ALBUM, Id: "7"}, Title: "Début", Year: 1993,
						Album: &kookboxv1.AlbumRef{Source: "local", Id: "7"}},
				},
				Tracks:  []*kookboxv1.Track{{Ref: &kookboxv1.TrackRef{Source: "local", Id: "1"}, Title: "Jóga", AddedUnixMs: proto.Int64(bigInt)}},
				More:    true,
				Offset:  100,
				Matched: true,
			},
		}}),
		"command_browse_source": command(&kookboxv1.Command{Id: "c11", Kind: &kookboxv1.Command_Browse{
			Browse: &kookboxv1.Browse{Source: "spotify", Node: &kookboxv1.BrowseNode{Kind: kookboxv1.BrowseKind_BROWSE_KIND_ALBUM, Id: "4aawyAB9vmqN3uQ7FjRGTy"}},
		}}),
		"result_ok_search_nodes": result(&kookboxv1.Result{CommandId: "c5", Outcome: &kookboxv1.Result_Search{
			Search: &kookboxv1.SearchResult{Groups: []*kookboxv1.SearchGroup{{
				Source: "spotify", Label: "Spotify", Status: kookboxv1.SearchGroupStatus_SEARCH_GROUP_STATUS_OK,
				Nodes: []*kookboxv1.LibraryNode{{
					Ref:   &kookboxv1.BrowseNode{Kind: kookboxv1.BrowseKind_BROWSE_KIND_ALBUM, Id: "4aawyAB9vmqN3uQ7FjRGTy"},
					Title: "Début", Year: 1993, Subtitle: "Björk", ArtUrl: "/art/spotify/ab", Link: "https://open.spotify.com/album/4aawyAB9vmqN3uQ7FjRGTy",
				}},
			}}},
		}}),
		"command_rate_track": command(&kookboxv1.Command{Id: "c13", Kind: &kookboxv1.Command_Rate{Rate: &kookboxv1.Rate{
			Stars: 2, NowPlaying: &kookboxv1.TrackRef{Source: "local", Id: "1"}, Target: &kookboxv1.Rate_Track{Track: &kookboxv1.TrackRef{Source: "local", Id: "1"}},
		}}}),
		"command_rate_album": command(&kookboxv1.Command{Id: "c14", Kind: &kookboxv1.Command_Rate{Rate: &kookboxv1.Rate{
			Target: &kookboxv1.Rate_Node{Node: &kookboxv1.BrowseNode{Kind: kookboxv1.BrowseKind_BROWSE_KIND_ALBUM, Id: "7"}},
		}}}),
		"result_ok_rate": result(&kookboxv1.Result{CommandId: "c13", Outcome: &kookboxv1.Result_Rate{
			Rate: &kookboxv1.RateResult{Tracks: 12, NowPlayingRating: proto.Uint32(0)},
		}}),
		"command_search_rated_by": command(&kookboxv1.Command{Id: "c15", Kind: &kookboxv1.Command_Search{
			Search: &kookboxv1.Search{Merged: true, Filter: kookboxv1.SearchFilter_SEARCH_FILTER_THREE_STARS, RatedBy: "u-ä"},
		}}),
		"command_browse_rated": command(&kookboxv1.Command{Id: "c16", Kind: &kookboxv1.Command_Browse{
			Browse: &kookboxv1.Browse{Filter: kookboxv1.SearchFilter_SEARCH_FILTER_RATED, RatedBy: "u2"},
		}}),
		"command_list_charts": command(&kookboxv1.Command{Id: "c17", Kind: &kookboxv1.Command_ListCharts{ListCharts: &kookboxv1.ListCharts{}}}),
		"result_ok_list_charts": result(&kookboxv1.Result{CommandId: "c17", Outcome: &kookboxv1.Result_ListCharts{
			ListCharts: &kookboxv1.ListChartsResult{Charts: []*kookboxv1.ChartInfo{
				{Id: "top-requesters", Name: "All Time Highest Requesters", Entity: kookboxv1.ChartEntity_CHART_ENTITY_USER, DrillTo: []string{"user-requests"}},
				{Id: "user-requests", Name: "{0}'s Requests", Entity: kookboxv1.ChartEntity_CHART_ENTITY_TRACK, Parent: kookboxv1.ChartEntity_CHART_ENTITY_USER},
			}},
		}}),
		"command_get_chart": command(&kookboxv1.Command{Id: "c18", Kind: &kookboxv1.Command_GetChart{
			GetChart: &kookboxv1.GetChart{ChartId: "user-requests", ParentId: "u-ä"},
		}}),
		"result_ok_get_chart": result(&kookboxv1.Result{CommandId: "c18", Outcome: &kookboxv1.Result_GetChart{GetChart: &kookboxv1.GetChartResult{
			Chart:        &kookboxv1.ChartInfo{Id: "user-requests", Name: "{0}'s Requests", Entity: kookboxv1.ChartEntity_CHART_ENTITY_TRACK, Parent: kookboxv1.ChartEntity_CHART_ENTITY_USER},
			Title:        "Zoë's Requests",
			ParentAvatar: "mic:indigo",
			Entries: []*kookboxv1.ChartEntry{
				{Rank: 1, Id: "1", Name: "Jóga", Detail: "Björk — Homogenic", Caption: "3 requests", Value: 3, Track: &kookboxv1.TrackRef{Source: "local", Id: "1"},
					TrackInfo: &kookboxv1.Track{Ref: &kookboxv1.TrackRef{Source: "local", Id: "1"}, Title: "Jóga", Artist: "Björk", Album: "Homogenic", ArtUrl: "/art/local/7?v=r1"}},
				{Rank: 1, Id: "2", Name: "Hunter", Caption: "3 requests", Value: 3, Track: &kookboxv1.TrackRef{Source: "spotify", Id: "spotify:track:x"}},
				{Rank: 3, Id: "u2", Name: "Narky", Avatar: "pets:pink", Caption: "Narky is shedding, on average, 0.005 tears per second", Value: 0.005},
			},
		}}}),
		"command_get_stats_track": command(&kookboxv1.Command{Id: "c19", Kind: &kookboxv1.Command_GetStats{GetStats: &kookboxv1.GetStats{
			Target: &kookboxv1.GetStats_Track{Track: &kookboxv1.TrackRef{Source: "spotify", Id: "spotify:track:ä"}},
		}}}),
		"command_get_stats_node": command(&kookboxv1.Command{Id: "c20", Kind: &kookboxv1.Command_GetStats{GetStats: &kookboxv1.GetStats{
			Target: &kookboxv1.GetStats_Node{Node: &kookboxv1.BrowseNode{Kind: kookboxv1.BrowseKind_BROWSE_KIND_ALBUM, Id: "42"}},
		}}}),
		"command_get_stats_user": command(&kookboxv1.Command{Id: "c21", Kind: &kookboxv1.Command_GetStats{GetStats: &kookboxv1.GetStats{
			Target: &kookboxv1.GetStats_UserId{UserId: "u-ä"},
		}}}),
		"result_ok_get_stats": result(&kookboxv1.Result{CommandId: "c21", Outcome: &kookboxv1.Result_GetStats{
			GetStats: &kookboxv1.GetStatsResult{Played: 12, Requested: 300, Skipped: 4, VotedOff: 1},
		}}),
		"result_ok_get_stats_zero": result(&kookboxv1.Result{CommandId: "c19", Outcome: &kookboxv1.Result_GetStats{
			GetStats: &kookboxv1.GetStatsResult{},
		}}),
		"command_join_room_tags": command(&kookboxv1.Command{Id: "c22", Kind: &kookboxv1.Command_JoinRoom{JoinRoom: &kookboxv1.JoinRoom{RoomId: "main", Tags: true}}}),
		"command_search_tag":     command(&kookboxv1.Command{Id: "c23", Kind: &kookboxv1.Command_Search{Search: &kookboxv1.Search{Merged: true, Tag: "80s"}}}),
		"command_browse_tag":     command(&kookboxv1.Command{Id: "c24", Kind: &kookboxv1.Command_Browse{Browse: &kookboxv1.Browse{Tag: "xmas"}}}),
		"result_ok_browse_tagged": result(&kookboxv1.Result{CommandId: "c24", Outcome: &kookboxv1.Result_Browse{Browse: &kookboxv1.BrowseResult{
			Tracks: []*kookboxv1.Track{{Ref: &kookboxv1.TrackRef{Source: "local", Id: "1"}, Title: "Jóga", Tags: []string{"chill", "xmas"}}},
		}}}),
		"command_list_tags": command(&kookboxv1.Command{Id: "c25", Kind: &kookboxv1.Command_ListTags{ListTags: &kookboxv1.ListTags{}}}),
		"result_ok_list_tags": result(&kookboxv1.Result{CommandId: "c25", Outcome: &kookboxv1.Result_ListTags{ListTags: &kookboxv1.ListTagsResult{
			Tags: []*kookboxv1.LibraryTag{{Name: "80s", Tracks: 212}, {Name: "xmas", Seasonal: true, Tracks: 48}, {Name: "empty"}},
		}}}),
		"command_create_tag":   command(&kookboxv1.Command{Id: "c26", Kind: &kookboxv1.Command_CreateTag{CreateTag: &kookboxv1.CreateTag{Name: "xmas", Seasonal: true}}}),
		"result_ok_create_tag": result(&kookboxv1.Result{CommandId: "c26", Outcome: &kookboxv1.Result_CreateTag{CreateTag: &kookboxv1.CreateTagResult{}}}),
		"command_apply_tags": command(&kookboxv1.Command{Id: "c27", Kind: &kookboxv1.Command_ApplyTags{ApplyTags: &kookboxv1.ApplyTags{
			Targets: []*kookboxv1.TagTarget{
				{Target: &kookboxv1.TagTarget_Track{Track: &kookboxv1.TrackRef{Source: "local", Id: "1"}}},
				{Target: &kookboxv1.TagTarget_Node{Node: &kookboxv1.BrowseNode{Kind: kookboxv1.BrowseKind_BROWSE_KIND_ALBUM, Id: "7"}}},
			},
			Add: []string{"80s", "party"}, Remove: []string{"xmas"},
		}}}),
		"result_ok_apply_tags": result(&kookboxv1.Result{CommandId: "c27", Outcome: &kookboxv1.Result_ApplyTags{ApplyTags: &kookboxv1.ApplyTagsResult{Tracks: 13}}}),
		"command_tag_summary": command(&kookboxv1.Command{Id: "c28", Kind: &kookboxv1.Command_TagSummary{TagSummary: &kookboxv1.TagSummary{
			Targets: []*kookboxv1.TagTarget{{Target: &kookboxv1.TagTarget_Node{Node: &kookboxv1.BrowseNode{Kind: kookboxv1.BrowseKind_BROWSE_KIND_ARTIST, Id: "42"}}}},
		}}}),
		"result_ok_tag_summary": result(&kookboxv1.Result{CommandId: "c28", Outcome: &kookboxv1.Result_TagSummary{TagSummary: &kookboxv1.TagSummaryResult{
			Tracks: 2, Tags: []*kookboxv1.TagCount{{Name: "80s", Tracks: 2}, {Name: "xmas", Tracks: 1}},
		}}}),
		"command_rename_tag":          command(&kookboxv1.Command{Id: "c29", Kind: &kookboxv1.Command_RenameTag{RenameTag: &kookboxv1.RenameTag{From: "xmas", To: "christmas"}}}),
		"result_ok_rename_tag":        result(&kookboxv1.Result{CommandId: "c29", Outcome: &kookboxv1.Result_RenameTag{RenameTag: &kookboxv1.RenameTagResult{Merged: true}}}),
		"command_delete_tag":          command(&kookboxv1.Command{Id: "c30", Kind: &kookboxv1.Command_DeleteTag{DeleteTag: &kookboxv1.DeleteTag{Name: "party"}}}),
		"result_ok_delete_tag":        result(&kookboxv1.Result{CommandId: "c30", Outcome: &kookboxv1.Result_DeleteTag{DeleteTag: &kookboxv1.DeleteTagResult{}}}),
		"command_set_tag_seasonal":    command(&kookboxv1.Command{Id: "c31", Kind: &kookboxv1.Command_SetTagSeasonal{SetTagSeasonal: &kookboxv1.SetTagSeasonal{Name: "xmas", Seasonal: true}}}),
		"result_ok_set_tag_seasonal":  result(&kookboxv1.Result{CommandId: "c31", Outcome: &kookboxv1.Result_SetTagSeasonal{SetTagSeasonal: &kookboxv1.SetTagSeasonalResult{}}}),
		"command_get_room_tag_filter": command(&kookboxv1.Command{Id: "c32", Kind: &kookboxv1.Command_GetRoomTagFilter{GetRoomTagFilter: &kookboxv1.GetRoomTagFilter{}}}),
		"result_ok_get_room_tag_filter": result(&kookboxv1.Result{CommandId: "c32", Outcome: &kookboxv1.Result_GetRoomTagFilter{GetRoomTagFilter: &kookboxv1.RoomTagFilterResult{
			Only: []string{"kids"}, Never: []string{"loud"}, Matching: 12,
		}}}),
		"command_set_room_tag_filter": command(&kookboxv1.Command{Id: "c33", Kind: &kookboxv1.Command_SetRoomTagFilter{SetRoomTagFilter: &kookboxv1.SetRoomTagFilter{
			Only: []string{"kids"}, Never: []string{"loud"},
		}}}),
		"result_ok_set_room_tag_filter": result(&kookboxv1.Result{CommandId: "c33", Outcome: &kookboxv1.Result_SetRoomTagFilter{SetRoomTagFilter: &kookboxv1.RoomTagFilterResult{
			Only: []string{"kids"}, Never: []string{"loud"},
		}}}),
		"event_tags_changed":   event(&kookboxv1.Event{RoomId: "room-1", AtUnixMs: atMs, Body: &kookboxv1.Event_TagsChanged{TagsChanged: &kookboxv1.TagsChanged{}}}),
		"command_get_policies": command(&kookboxv1.Command{Id: "c34", Kind: &kookboxv1.Command_GetPolicies{GetPolicies: &kookboxv1.GetPolicies{PreviewUserId: "u-2"}}}),
		"result_ok_get_policies": result(&kookboxv1.Result{CommandId: "c34", Outcome: &kookboxv1.Result_GetPolicies{GetPolicies: &kookboxv1.GetPoliciesResult{
			Policies: []*kookboxv1.ScopedPolicy{
				{Permission: "request_track", Spec: &kookboxv1.PolicySpec{Rules: []*kookboxv1.PolicyRule{{}}}, Scope: &kookboxv1.ScopedPolicy_RoomDefault{RoomDefault: true}},
				{Permission: "skip", Spec: &kookboxv1.PolicySpec{Rules: []*kookboxv1.PolicyRule{{
					Days:       []kookboxv1.Weekday{kookboxv1.Weekday_WEEKDAY_SATURDAY},
					FromMinute: proto.Uint32(480), ToMinute: proto.Uint32(1050),
					QuotaCount: proto.Uint32(2), QuotaWindowMinutes: proto.Uint32(60),
				}}}, Scope: &kookboxv1.ScopedPolicy_Role{Role: "listener"}},
				{Permission: "vote", Spec: &kookboxv1.PolicySpec{Rules: []*kookboxv1.PolicyRule{{Deny: true}}}, Scope: &kookboxv1.ScopedPolicy_UserId{UserId: "u-2"}},
			},
			TimeZone: "Europe/London",
			NowLocal: "2026-12-18T15:12",
			Preview: &kookboxv1.PolicyPreview{
				Role: "listener",
				Window: &kookboxv1.PolicyWindow{Windows: []*kookboxv1.PermissionWindow{
					{Permission: "request_track", Allowed: true, Limited: true, Remaining: 1, Limit: 2, WindowMinutes: 60, ResetsAtUnixMs: proto.Int64(atMs)},
					{Permission: "skip"},
				}},
				Sources: []string{"role", ""},
			},
		}}}),
		"result_ok_search_rated": result(&kookboxv1.Result{CommandId: "c15", Outcome: &kookboxv1.Result_Search{
			Search: &kookboxv1.SearchResult{Groups: []*kookboxv1.SearchGroup{
				{Source: "library", Label: "Library", Status: kookboxv1.SearchGroupStatus_SEARCH_GROUP_STATUS_OK, Tracks: []*kookboxv1.Track{
					{Ref: &kookboxv1.TrackRef{Source: "local", Id: "1"}, Title: "Jóga", Rating: proto.Uint32(3)},
					{Ref: &kookboxv1.TrackRef{Source: "local", Id: "2"}, Title: "Hunter"},
				}},
			}},
		}}),
		"result_ok_join_room": result(&kookboxv1.Result{CommandId: "c1", Outcome: &kookboxv1.Result_JoinRoom{
			JoinRoom: &kookboxv1.JoinRoomResult{Epoch: "ep-ä", Seq: uint64(bigInt), Resumed: true},
		}}),
		"result_ok_request": result(&kookboxv1.Result{CommandId: "c2", Outcome: &kookboxv1.Result_Request{
			Request: &kookboxv1.RequestResult{EntryIds: []string{"e1", "e2"}},
		}}),
		"result_ok_search": result(&kookboxv1.Result{CommandId: "c4", Outcome: &kookboxv1.Result_Search{
			Search: &kookboxv1.SearchResult{
				Tracks: []*kookboxv1.Track{entry("e1", "", 1).GetTrack(), entry("e2", "", 2).GetTrack()},
				Total:  1234,
				Page:   2,
			},
		}}),
		"result_error_quota": result(&kookboxv1.Result{CommandId: "c2", Outcome: &kookboxv1.Result_Error{
			Error: &kookboxv1.Error{
				Code:          kookboxv1.ErrorCode_ERROR_CODE_QUOTA,
				RetryAtUnixMs: proto.Int64(atMs),
				Detail:        "3 per hour",
			},
		}}),
		"result_error_banned_permanent": result(&kookboxv1.Result{CommandId: "c2", Outcome: &kookboxv1.Result_Error{
			Error: &kookboxv1.Error{Code: kookboxv1.ErrorCode_ERROR_CODE_BANNED, Detail: "banned"},
		}}),
		"result_error_unavailable": result(&kookboxv1.Result{CommandId: "c3", Outcome: &kookboxv1.Result_Error{
			Error: &kookboxv1.Error{Code: kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, Source: "subsonic"},
		}}),
		"event_snapshot":             event(snap),
		"event_snapshot_idle":        event(idle),
		"event_track_changed":        event(tc),
		"event_track_changed_filler": event(tcFiller),
		"event_queue_changed":        event(qc),
		"envelope_reload":            Reload(),
	}
}

const unknownField = protowire.Number(99)

func withUnknown(b []byte) []byte {
	b = protowire.AppendTag(b, unknownField, protowire.BytesType)
	return protowire.AppendString(b, "future")
}

func mustMarshal(t *testing.T, m proto.Message) []byte {
	t.Helper()
	b, err := proto.MarshalOptions{Deterministic: true}.Marshal(m)
	if err != nil {
		t.Fatal(err)
	}
	return b
}

func eventEnvelopeBytes(t *testing.T, ev []byte) []byte {
	t.Helper()
	b := mustMarshal(t, &kookboxv1.Envelope{Protocol: Version})
	b = protowire.AppendTag(b, 12, protowire.BytesType)
	return protowire.AppendBytes(b, ev)
}

func unknownGoldens(t *testing.T) map[string][]byte {
	body := eventEnvelopeBytes(t, withUnknown(mustMarshal(t, roomEvent(10))))

	qc := mustMarshal(t, &kookboxv1.QueueChanged{Reason: kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_FILLER})
	qc = protowire.AppendTag(qc, 3, protowire.BytesType)
	qc = protowire.AppendBytes(qc, withUnknown(nil))
	ev := mustMarshal(t, roomEvent(11))
	ev = protowire.AppendTag(ev, 12, protowire.BytesType)
	ev = protowire.AppendBytes(ev, qc)

	return map[string][]byte{
		"event_unknown_body":     body,
		"event_queue_op_unknown": eventEnvelopeBytes(t, ev),
	}
}

func goldenPath(name string) string { return filepath.Join(goldenDir, name+".binpb") }

func TestGolden(t *testing.T) {
	known := goldens()
	unknown := unknownGoldens(t)

	want := map[string][]byte{}
	for name, env := range known {
		want[name] = mustMarshal(t, env)
	}
	for name, b := range unknown {
		want[name] = b
	}

	if *update {
		if err := os.MkdirAll(goldenDir, 0o755); err != nil {
			t.Fatal(err)
		}
		for name, b := range want {
			if err := os.WriteFile(goldenPath(name), b, 0o644); err != nil {
				t.Fatal(err)
			}
		}
	}

	files, err := filepath.Glob(filepath.Join(goldenDir, "*.binpb"))
	if err != nil {
		t.Fatal(err)
	}
	var onDisk []string
	for _, f := range files {
		onDisk = append(onDisk, strings.TrimSuffix(filepath.Base(f), ".binpb"))
	}
	var names []string
	for name := range want {
		names = append(names, name)
	}
	slices.Sort(onDisk)
	slices.Sort(names)
	if !slices.Equal(onDisk, names) {
		t.Fatalf("fixtures on disk %v, builders %v", onDisk, names)
	}

	for name, wantBytes := range want {
		t.Run(name, func(t *testing.T) {
			got, err := os.ReadFile(goldenPath(name))
			if err != nil {
				t.Fatal(err)
			}
			var env kookboxv1.Envelope
			if err := proto.Unmarshal(got, &env); err != nil {
				t.Fatal(err)
			}
			if expected, ok := known[name]; ok && !proto.Equal(&env, expected) {
				t.Errorf("decoded %v, want %v", &env, expected)
			}
			if !bytes.Equal(mustMarshal(t, &env), got) {
				t.Error("re-encoding the decoded fixture changed its bytes")
			}
			if !bytes.Equal(got, wantBytes) {
				t.Error("fixture is stale: run make golden")
			}
		})
	}
}

func TestGoldenUnknownFieldsDecode(t *testing.T) {
	read := func(name string) *kookboxv1.Envelope {
		b, err := os.ReadFile(goldenPath(name))
		if err != nil {
			t.Fatal(err)
		}
		var env kookboxv1.Envelope
		if err := proto.Unmarshal(b, &env); err != nil {
			t.Fatal(err)
		}
		return &env
	}

	ev := read("event_unknown_body").GetEvent()
	if ev.GetBody() != nil || len(ev.ProtoReflect().GetUnknown()) == 0 {
		t.Errorf("unknown body: body %v, unknown %d bytes", ev.GetBody(), len(ev.ProtoReflect().GetUnknown()))
	}

	ops := read("event_queue_op_unknown").GetEvent().GetQueueChanged().GetOps()
	if len(ops) != 1 || ops[0].GetOp() != nil || len(ops[0].ProtoReflect().GetUnknown()) == 0 {
		t.Errorf("unknown queue op: %v", ops)
	}
}
