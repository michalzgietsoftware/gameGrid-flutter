import type { TemplateDef } from "./common.ts";
import { leagueInvitation } from "./league_invitation.ts";
import { refereeAssignmentRequested } from "./referee_assignment_requested.ts";
import { refereeAssignmentCancelled } from "./referee_assignment_cancelled.ts";
import { refereeAssignmentDeclined } from "./referee_assignment_declined.ts";
import { teamLinkRequested } from "./team_link_requested.ts";
import { resultAwaitingApproval } from "./result_awaiting_approval.ts";
import { playoffTie } from "./playoff_tie.ts";

/** The seven templates of the outbox CHECK constraint (migrations 20261214170000 and 20261231110000). Keep the two in step. */
export const TEMPLATES: Record<string, TemplateDef> = {
  league_invitation: leagueInvitation,
  referee_assignment_requested: refereeAssignmentRequested,
  referee_assignment_cancelled: refereeAssignmentCancelled,
  referee_assignment_declined: refereeAssignmentDeclined,
  team_link_requested: teamLinkRequested,
  result_awaiting_approval: resultAwaitingApproval,
  playoff_tie: playoffTie,
};
