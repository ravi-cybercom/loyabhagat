# 08 · Play Store listing (draft)

> **Draft for review.** Everything here is text to paste into Play Console
> once the sansthan has a developer account. Words in [square brackets] are
> for the sansthan to fill in. Gujarati text should be checked by a native
> reader before it goes live. Submitting the listing, the Data safety form
> and the content rating questionnaire is done by the sansthan in Play
> Console.

## 1. Store listing

| Field | Text |
|---|---|
| App name (30 max) | Loya Bhagat |
| Package | org.loyabhagat.loya_bhagat |
| Category | Productivity |
| Tags | Community, Organiser |
| Contact email | [support email] |
| Website | [sansthan website, optional] |
| Privacy policy URL | [public web address of docs/07, see section 5] |

### Short description (80 characters max)

English (74 characters):

> Devotee records for the sansthan: relatives, addresses, seva and branches.

Gujarati:

> સંસ્થા માટે ભક્તોની માહિતી: પરિવાર, સરનામાં, સેવા અને શાખા.

### Full description (4,000 characters max)

English:

> Loya Bhagat is the sansthan's own app for keeping devotee records in one
> safe place. It is meant for devotees of [sansthan name] and the sevaks and
> administrators who look after them.
>
> **For devotees**
> - Register yourself, read the consent, and send your details for approval.
> - See your own record and ask for a change when something is out of date.
> - Use the app in English or Gujarati.
>
> **For sevaks and administrators**
> - Find devotees quickly by name, phone, branch, area or category.
> - Link relatives to each other, with relationships that stay on record after a
>   marriage.
> - Record home, native and temporary addresses, and place them on a map.
> - Note seva, Sants, education, occupation, languages and more.
> - Each person sees only the regions and details their role allows.
> - Bring in existing lists from spreadsheets.
> - Every change is kept in an activity log.
>
> **Privacy first**
> - Sign in with Google or a one-time email code. There are no passwords to
>   remember or leak.
> - Administrators must use two-step verification.
> - Photographs are stored privately, and access is checked on the server
>   for every request.
> - No ads and no tracking. The map uses free, open-source map tiles.
>
> Loya Bhagat is for adults. Children's details are added by their parents
> or by sevaks.

Gujarati:

> લોયા ભગત એ સંસ્થાની પોતાની એપ છે, જેમાં ભક્તોની માહિતી એક સુરક્ષિત
> જગ્યાએ રાખવામાં આવે છે. તે [સંસ્થાનું નામ]ના ભક્તો અને તેમની સંભાળ
> રાખતા સેવકો અને વ્યવસ્થાપકો માટે છે.
>
> **ભક્તો માટે**
> - જાતે નોંધણી કરો, સંમતિ વાંચો અને મંજૂરી માટે તમારી માહિતી મોકલો.
> - તમારી પોતાની માહિતી જુઓ અને કંઈ બદલવાનું હોય તો ફેરફાર માટે કહો.
> - એપ અંગ્રેજી અથવા ગુજરાતીમાં વાપરો.
>
> **સેવકો અને વ્યવસ્થાપકો માટે**
> - નામ, પરિવાર, શાખા, વિસ્તાર કે વર્ગથી ભક્તોને ઝડપથી શોધો.
> - પરિવારોને સાથે રાખો; લગ્ન પછી પણ સંબંધો નોંધમાં રહે છે.
> - ઘર, વતન અને હંગામી સરનામાં નોંધો અને નકશા પર બતાવો.
> - સેવા, સંતો, અભ્યાસ, વ્યવસાય, ભાષાઓ અને વધુ નોંધો.
> - દરેક વ્યક્તિ ફક્ત પોતાની ભૂમિકાને મંજૂર વિસ્તાર અને માહિતી જ જુએ છે.
> - જૂની યાદીઓ સ્પ્રેડશીટમાંથી લાવો.
> - દરેક ફેરફાર પ્રવૃત્તિ નોંધમાં રહે છે.
>
> **ગોપનીયતા પહેલાં**
> - Google અથવા ઈમેલ પર આવતા એક વખતના કોડથી પ્રવેશ કરો; કોઈ પાસવર્ડ નથી.
> - વ્યવસ્થાપકો માટે બે-પગલાંની ચકાસણી ફરજિયાત છે.
> - ફોટા ખાનગી રીતે રાખવામાં આવે છે અને દરેક વિનંતી વખતે સર્વર પર
>   પરવાનગી તપાસાય છે.
> - કોઈ જાહેરાત નથી, કોઈ ટ્રેકિંગ નથી. નકશો મફત, ઓપન-સોર્સ છે.
>
> લોયા ભગત પુખ્ત વયના લોકો માટે છે. બાળકોની માહિતી તેમના માતા-પિતા અથવા
> સેવકો ઉમેરે છે.

### Graphics still needed

| Asset | Size | Notes |
|---|---|---|
| App icon | 512 × 512 PNG | The launcher icon has not changed since the project was set up (Flutter's default) and should be replaced first. |
| Feature graphic | 1024 × 500 PNG or JPG | Name plus a simple temple or map motif. |
| Phone screenshots | 2 to 8, 1080 × 1920 or larger | Suggested: sign-in, devotee list, profile, family tree, map, activity log. Use made-up sample devotees, never real people's details or photos. |

## 2. App content answers

| Section | Suggested answer |
|---|---|
| Ads | No, the app has no ads. |
| Target audience | 18 and over only. Not designed for children. |
| App access | Restricted. Reviewers need a way in, see below. |
| Government app | No. |
| Financial features | None. |
| Health | Not a health app. |
| News app | No. |

**App access for reviewers.** Google's reviewers must be able to sign in.
Without an approved account they only reach the registration screen. The
simplest way is a dedicated reviewer Google account, for example
[reviewer address], approved in the app with the Viewer role and a sample
region that holds only made-up devotees. Put that account and these steps in
Play Console under App access:

> Sign in with Google using the account given. The account has read-only
> access to a demo region with sample data.

### Content rating questionnaire (IARC)

Suggested answers: no violence, sexual content, bad language, drugs,
gambling or purchases. Users do not chat with each other. The questionnaire
asks whether the app shares a user's location with other users: addresses
and their map pins are visible to authorised administrators, so the honest
answer is yes. Expect a rating of Everyone or Rated for 3+, with a note about
location sharing.

## 3. Data safety form

The form asks what data leaves the phone. The answers below match what the
app does today (checked against the code on 18 December 2026). Data handled
by service providers on the sansthan's behalf (Supabase, the email service,
Google sign-in, OpenFreeMap, Esri, EOX) does not count as "shared" in Google's terms.

**Overview answers**

| Question | Answer |
|---|---|
| Does the app collect or share any of the required user data types? | Yes |
| Is all collected data encrypted in transit? | Yes (HTTPS only) |
| Can users ask for their data to be deleted? | Yes, in the app and on a web page, see section 4 |
| Data shared with third parties | None |

**Data collected**

For every row: collected, not shared, processed on the server (not
ephemeral). Purposes are App functionality and Account management unless the
row says otherwise.

| Play data type | What the app keeps | Required or optional |
|---|---|---|
| Name | Names in English and Gujarati, father's name | Required |
| Email address | Sign-in email, contact email | Required |
| User IDs | Sign-in account ID | Required |
| Address | Home, native and temporary addresses, with map pins | Optional |
| Phone number | Contact numbers | Optional |
| Political or religious beliefs | Membership of the sansthan, seva, Sants, joined through | Required (see note) |
| Other info | Gender, date of birth, education, occupation, languages, vehicles (type and count only), notes | Optional |
| Health info | Blood group | Optional (see note) |
| Photos | Devotee photograph | Optional |
| Precise location | Phone location, only when the user taps for their current position in the address picker | Optional |
| Approximate location | Same as above (the permission is requested together) | Optional |
| Other actions (App activity) | Activity log of who changed which record and when; purpose also Fraud prevention, security and compliance | Required |

**Not collected:** financial info, messages, contacts, calendar, files
other than imported spreadsheets that stay in the sansthan's records, web
browsing, audio, video, installed apps, crash logs, diagnostics, device IDs,
advertising IDs.

**Notes for the sansthan to decide**

- **Religious beliefs.** Being on a sansthan's devotee list says something
  about a person's faith. Declaring it is the safe answer. A legal reviewer
  may say otherwise.
- **Blood group.** Google lists medical information under Health info.
  Declaring it is the safe answer. If you would rather not, the field could
  be removed from the app.
- If the app later adds crash reporting or analytics, this form and the
  privacy policy must both be updated before that release.

## 4. Account deletion

Google Play requires every app that lets people create an account to offer
both of these, and the app now has both (built 18 Dec 2026, M16):

1. **Inside the app**: Menu → Delete my account. Any signed-in user can ask,
   and withdraw while the request waits. Admins decide it in Menu → Deletion
   requests.
2. **On the web**: `site/delete-account.html`, a plain page that explains
   both ways to ask and what is deleted and kept. Fill in the [square
   brackets], host it with the privacy policy (section 5), and paste its
   address into Play Console under App content → Data deletion.

Answers for Play Console's data deletion questions:

| Question | Answer |
|---|---|
| Delete account URL | [public address of site/delete-account.html] |
| Can users ask for some data to be deleted without deleting the account? | Yes: by email to [privacy contact email], or Ask for a change on the home screen |
| Data deleted with the account | Name, email, user IDs, address, phone, other info, health info, photos, precise and approximate location |
| Data kept, and why | Family relationships without the person's details, so other records stay correct; an activity-log entry that an erase happened; anything the law requires |
| How long until deletion | Within [30] days of the request; backups overwritten within [7 days] |

## 5. Hosting the privacy policy

Play Console needs a public web address for the privacy policy, one that
opens without signing in. Options at no cost:

- a page on the sansthan's existing website;
- GitHub Pages from a public repository that holds only the policy (the
  app's own repository should stay private);
- a Google Sites page.

Publish docs/07 there after the placeholders are filled and a lawyer has
looked at it, then paste the address into the listing and into Play
Console's App content section.
