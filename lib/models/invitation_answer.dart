/// The answer to a league invitation in the app (S142, `respond_league_invitation`). A marker for a
/// refusal-free answer: nothing in the app reads the accepted flag, the league or the role of the
/// result, so it carries no fields (S171). The error cases are the `Err` side of the service result.
class InvitationAnswer {
  const InvitationAnswer();
}
