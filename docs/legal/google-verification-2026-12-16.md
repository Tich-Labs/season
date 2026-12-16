# Google OAuth verification — privacy policy fixes

**Reviewed URL (what Google sees):** https://www.season.vision/beta-datenschutzhinweise/

Google's review (project 234466905454 / season-web-app-1) rejected the policy for two
reasons:

1. It does not state **with whom Google user data is shared, transferred, or disclosed**.
2. It does not specify **data protection mechanisms for sensitive data**.

The live page already covers a lot of this, but only generically ("Wer Zugriff auf deine
Daten hat", "Wie deine Daten gespeichert und geschützt sind"). It never uses the explicit
"Google-Nutzerdaten" sharing/transfer/disclosure language, and it never frames the
protection section as "sensible Daten" — and it is missing the OAuth-token protection
bullet entirely. Google's reviewer scans for those exact things.

Add the two sections below to the live page (Framer editor). Paste them as their own
sections. Suggested placement: right after "Wer Zugriff auf deine Daten hat".

---

## Section to add 1 — Weitergabe, Übermittlung und Offenlegung von Google-Nutzerdaten

Wenn du dich über „Mit Google anmelden" anmeldest, erhalten wir aus deinem Google-Konto
nur deinen Namen, deine E-Mail-Adresse und deine Google-Konto-Kennung. Wenn du deinen
Google-Kalender verbindest, greifen wir auf die von dir freigegebenen Kalenderdaten zu
(z. B. Termine, Titel, Zeiten und Beschreibungen). Diese Google-Nutzerdaten behandeln wir
besonders streng und geben sie nur wie folgt weiter:

- **Kein Verkauf, keine Werbung:** Wir verkaufen Google-Nutzerdaten nicht, nutzen sie nicht
  für Werbung oder werbliche Profilbildung und geben sie nicht an Werbenetzwerke,
  Datenhändler oder ähnliche Dritte weiter.
- **Dienstleister (Auftragsverarbeiter) in unserem Auftrag:** Zur Bereitstellung des
  Dienstes können Google-Nutzerdaten an unsere technischen Dienstleister übermittelt werden
  — Hosting (Render Services, Inc.), E-Mail-Versand (Resend) und Fehlerüberwachung (Sentry).
  Diese verarbeiten die Daten ausschließlich nach unseren Weisungen, sind vertraglich zu
  Vertraulichkeit und Datenschutz verpflichtet (Art. 28 DSGVO) und nutzen sie nicht für
  eigene Zwecke.
- **Google selbst:** Zur Bereitstellung der von dir gewünschten Funktion werden Daten wie
  erforderlich zwischen Season und Google übertragen (z. B. bei der Anmeldung über Google
  oder beim Abgleich deines Google-Kalenders).
- **Gesetzliche Anforderungen:** Wir legen Google-Nutzerdaten offen, wenn wir gesetzlich
  dazu verpflichtet sind, etwa durch eine durchsetzbare behördliche oder gerichtliche
  Anordnung.
- **Schutz von Sicherheit und Rechten:** Wir können Google-Nutzerdaten offenlegen, soweit
  dies zum Schutz der Sicherheit und Rechte von Nutzer:innen, Season oder anderen sowie zur
  Erkennung und Verhinderung von Betrug oder Missbrauch erforderlich ist.

Darüber hinaus geben wir Google-Nutzerdaten an keine weiteren Dritten weiter. Unsere Nutzung
und Übermittlung von Informationen aus Google-APIs entspricht der **Google API Services User
Data Policy**, einschließlich der Anforderungen zur **eingeschränkten Nutzung (Limited Use)**.

---

## Section to add 2 — Schutzmaßnahmen für sensible Daten (Gesundheits- und Google-Nutzerdaten)

Deine Zyklus- und Gesundheitsdaten sind besonders geschützte („sensible") Daten im Sinne von
Art. 9 DSGVO. Auch deine Google-Nutzerdaten schützen wir mit demselben hohen Maß. Zum Schutz
dieser sensiblen Daten setzen wir insbesondere folgende technische und organisatorische
Maßnahmen ein:

- **Verschlüsselte Übertragung:** Alle Daten werden zwischen deinem Gerät und unseren Servern
  über HTTPS/TLS verschlüsselt übertragen.
- **Verschlüsselung im Ruhezustand:** Die Datenbank ist im Ruhezustand verschlüsselt (AES-256).
- **Zugriffskontrollen:** Der Zugriff auf Produktionssysteme und gespeicherte Daten ist auf die
  ausgewählten Personen beschränkt, die ihn für Betrieb, Support oder Fehlerbehebung benötigen;
  alle Admin-Zugänge sind durch Zwei-Faktor-Anmeldung geschützt.
- **Schutz von Zugangsdaten und Token:** Passwörter werden ausschließlich als Hashwert
  gespeichert. OAuth-Zugriffs- und Refresh-Token sowie Zugangsdaten verbundener Konten (z. B.
  Google) werden serverseitig in zugriffsgeschützten Systemen gespeichert und nur zur
  Bereitstellung der von dir angeforderten Verbindung verwendet.
- **Datenminimierung:** Wir erheben nur die für die gewünschte Funktion erforderlichen Daten
  und beschränken den internen Zugriff auf das notwendige Maß.
- **Vertraulichkeit und Auftragsverarbeitung:** Alle Beteiligten sind zur Vertraulichkeit
  verpflichtet; mit unseren Dienstleistern bestehen Verträge zur Auftragsverarbeitung
  (Art. 28 DSGVO).
- **Überwachung und Reaktion auf Sicherheitsvorfälle:** Wir setzen Logging und Fehlerüberwachung
  ein, um die Sicherheit zu erhalten, und ergreifen Maßnahmen zur Behebung von Vorfällen.
- **Deine Kontrolle:** Du kannst verbundene Kalender jederzeit trennen und dein Konto samt
  deiner Daten löschen.

Hinweis zur Beta: Während der Beta sind deine Einträge noch nicht zusätzlich
Ende-zu-Ende-verschlüsselt und damit für berechtigte Personen unseres Tech-Teams technisch
lesbar; wir beschränken den Zugriff und nutzen die Daten nur zum Betrieb des Dienstes.

---

## Reply to Google (paste into the email thread, then send)

> Hello,
>
> We have updated our privacy policy at
> https://www.season.vision/beta-datenschutzhinweise/ to address both items:
>
> 1. **Sharing, transfer, and disclosure of Google user data** — we added a dedicated
>    section "Weitergabe, Übermittlung und Offenlegung von Google-Nutzerdaten" that states
>    the specific third parties with whom Google user data is shared (service
>    providers/processors: Render for hosting, Resend for email, Sentry for error
>    monitoring; Google itself to provide the requested sign-in/calendar connection; and
>    disclosures required by law or for security/rights protection), confirms we do not
>    sell Google user data or use it for advertising, and states compliance with the
>    Google API Services User Data Policy including the Limited Use requirements.
>
> 2. **Data protection mechanisms for sensitive data** — we added a dedicated section
>    "Schutzmaßnahmen für sensible Daten (Gesundheits- und Google-Nutzerdaten)" describing
>    encryption in transit (HTTPS/TLS), encryption at rest (AES-256), role-based access
>    controls with two-factor authentication, hashed passwords and server-side protected
>    OAuth tokens, data minimization, confidentiality/processor agreements (Art. 28 GDPR),
>    monitoring and incident response, and user controls.
>
> Please continue the verification. Let us know if anything further is needed.
