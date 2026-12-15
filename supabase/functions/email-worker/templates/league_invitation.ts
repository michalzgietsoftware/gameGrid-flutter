import { baseUrl, compose, type TemplateDef } from "./common.ts";

const ROLE: Record<"en" | "pl", Record<string, string>> = {
  en: { admin: "administrator", viewer: "viewer" },
  pl: { admin: "administrator", viewer: "obserwator" },
};

/** Invitation to a league (S60). The token is the raw invitation token; the database keeps only its hash. */
export const leagueInvitation: TemplateDef = {
  fields: { leagueName: "text", role: "role", token: "token" },
  render(p, locale, siteUrl) {
    const url = `${baseUrl(siteUrl)}/invitations/${p.token}`;
    if (locale === "pl") {
      return compose(locale, {
        subject: `Zaproszenie do ligi ${p.leagueName}`,
        paragraphs: [
          `Zaproszono Cię do ligi ${p.leagueName} w roli: ${ROLE.pl[p.role]}.`,
          "Otwórz link, aby zaakceptować zaproszenie. Link działa jednorazowo i wygasa.",
        ],
        action: { label: "Zaakceptuj zaproszenie", url },
      });
    }
    return compose(locale, {
      subject: `Invitation to league ${p.leagueName}`,
      paragraphs: [
        `You have been invited to league ${p.leagueName} as ${ROLE.en[p.role]}.`,
        "Open the link to accept. The link works once and expires.",
      ],
      action: { label: "Accept the invitation", url },
    });
  },
};
