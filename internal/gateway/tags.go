package gateway

import kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"

func (s *session) tagCommand(id string, cmd *kookboxv1.Command) {
	t := s.g.cfg.Tagger
	if s.unavailable(id, t == nil, "tags are not available") {
		return
	}
	switch kind := cmd.GetKind().(type) {
	case *kookboxv1.Command_ListTags:
		serviceCommand(s, id, kind.ListTags, t.ListTags, func(ok *kookboxv1.ListTagsResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_ListTags{ListTags: ok}}
		})
	case *kookboxv1.Command_CreateTag:
		serviceCommand(s, id, kind.CreateTag, t.CreateTag, func(ok *kookboxv1.CreateTagResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_CreateTag{CreateTag: ok}}
		})
	case *kookboxv1.Command_ApplyTags:
		serviceCommand(s, id, kind.ApplyTags, t.ApplyTags, func(ok *kookboxv1.ApplyTagsResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_ApplyTags{ApplyTags: ok}}
		})
	case *kookboxv1.Command_TagSummary:
		serviceCommand(s, id, kind.TagSummary, t.TagSummary, func(ok *kookboxv1.TagSummaryResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_TagSummary{TagSummary: ok}}
		})
	case *kookboxv1.Command_RenameTag:
		serviceCommand(s, id, kind.RenameTag, t.RenameTag, func(ok *kookboxv1.RenameTagResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_RenameTag{RenameTag: ok}}
		})
	case *kookboxv1.Command_DeleteTag:
		serviceCommand(s, id, kind.DeleteTag, t.DeleteTag, func(ok *kookboxv1.DeleteTagResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_DeleteTag{DeleteTag: ok}}
		})
	case *kookboxv1.Command_SetTagSeasonal:
		serviceCommand(s, id, kind.SetTagSeasonal, t.SetTagSeasonal, func(ok *kookboxv1.SetTagSeasonalResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_SetTagSeasonal{SetTagSeasonal: ok}}
		})
	}
}
