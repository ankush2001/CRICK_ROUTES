# Real-player test kit

**For:** the founder, running **3 in-person sessions** with club players.
**Owner:** Kabir (Growth). **Status:** draft. The founder needs to say yes before anyone is contacted, and Maya needs to review the under-18 version before it's used.
**Why:** the [October usability panel](../USABILITY_PANEL_2026-10.md) was AI agents role-playing users. These sessions check its findings with real people, using the same 7 tasks so the results can be compared.

Builds on [marketing/interview-guide.md](../../marketing/interview-guide.md) (the discovery interview) and the [data guardrails](../NEXT.md#data-guardrails-mandatory). This kit is a **usability test**: people use the app while you watch. It's not a full interview. If there's time, the interview guide's trust-and-money questions can follow afterwards.

**Ground rules for every session**
- The founder recruits and runs everything. Agents don't message anyone.
- Use **codes, not names** (R1, R2, R3) in anything that goes into the repo or to the team.
- **Only fake data goes into the app.** Testers type made-up team and player names, never real names or numbers.
- **Nothing is recorded** unless the person (or, for under-18s, the parent) says yes out loud and ticks the box. Screen only, never faces. Delete within 7 days of writing up the notes.
- Collect nothing you won't use: no email, no address, no date of birth, no photos.
- Thank-you: early beta access only. A gift or gift card costs money and needs the founder's yes.

---

## 1. Before the first session: founder checklist

| # | Do this | Why |
|---|---|---|
| 1 | Approve this kit. **Decide whether under-18s take part at all** (see section 3). | The interview guide currently says "no under-18s interviewed". A junior usability session is a change, so Maya should review it first. |
| 2 | Put a **standalone build** on your iPhone that runs **without the Mac and Metro**. Ask Quinn or Dev (local Xcode and your personal Apple ID, ₹0). | A Debug dev client needs Metro running on the Mac, which won't work at the nets. |
| 3 | Reinstall that build **in the week of the sessions**. | With free Apple ID signing, the app stops opening after about 7 days. Check the expiry date in Xcode. |
| 4 | **Android:** decide yes or no on an EAS `preview` cloud build (section 6). | It's a cloud build. Check your Expo plan, because it may use up your build quota or cost money. |
| 5 | Write down the build's commit (`git log -1 --oneline`) for the results log. | So results can be matched to a build. |
| 6 | Print **3 notes sheets** (section 5), plus guardian forms (section 3) if a junior is coming. | Paper is quicker than typing, and the tester isn't watching you type. |
| 7 | Prepare the phone (see "Phone setup" below). | So every tester starts from the same place. |

**Phone setup (before each session)**
- Charged, Do Not Disturb on, other apps closed. Notifications off, so your messages don't pop up.
- In the app: delete any matches and teams left by the previous tester, so task 1 really starts "from nothing". The built-in example session can stay.
- Text size: ask the tester if they use bigger text on their own phone. If they do, set yours to match (Settings › Display & Brightness › Text Size) and write it on the sheet. Put it back afterwards.
- Light or dark: if you're outdoors, ask if they'd like Sunlight mode. Note it either way.

---

## 2. Recruiting message (WhatsApp, the founder sends it personally)

Send it one-to-one, not to a group, so nobody feels pressured in front of teammates.

**English**
> Hi [name]! I'm building a cricket app for club players: match scoring, your own stats and net videos in one place, no ads. Could you give me 30 minutes to try it while I watch? I just want to see where it's confusing. No selling, nothing to buy.
> If you have an iPhone, you'd use mine, in person. If you have Android, I may be able to send you a test version.
> After nets or at the weekend, whatever suits you. You'd get early access to the beta. And no worries at all if you can't.

**हिन्दी**
> नमस्ते [नाम]! मैं क्लब क्रिकेट खेलने वालों के लिए एक ऐप बना रहा हूँ: मैच की स्कोरिंग, आपके अपने आँकड़े और नेट्स के वीडियो, सब एक जगह, और कोई ऐड नहीं। क्या आप आधा घंटा निकालकर इसे एक बार चलाकर देखेंगे? मैं बस देखना चाहता हूँ कि लोग कहाँ अटकते हैं। कुछ बेचना नहीं है, कुछ ख़रीदना नहीं है।
> आपके पास iPhone है तो मेरे फ़ोन पर ही आज़मा लीजिए, मिलकर। Android है तो शायद आपको टेस्ट वाला वर्ज़न भेज सकूँ।
> नेट्स के बाद या वीकेंड पर, जब आपको ठीक लगे। बदले में बीटा सबसे पहले आपको मिलेगा। और न हो पाए तो बिल्कुल कोई बात नहीं।

**If a junior is interested:** don't message the child. Talk to the parent, or ask the coach to pass the message to the parent. Use the parent version below.

**For the parent (English)**
> Hi [name], I'm building a cricket app for club players and I'm asking a few players to try it while I watch, for about 30 minutes, at [the club / the nets]. [Child's first name] mentioned they'd like to try it. Could they take part? You'd be very welcome to sit with them, or if you can't come I'd need your written OK first. Nothing is recorded, I won't take any contact details from them, and they'd only type made-up names into the app. Happy to answer any questions.

**For the parent (हिन्दी)**
> नमस्ते [नाम], मैं क्लब क्रिकेट के लिए एक ऐप बना रहा हूँ और कुछ खिलाड़ियों से इसे आज़माकर देखने को कह रहा हूँ। करीब 30 मिनट लगेंगे, [क्लब / नेट्स] पर, और मैं बस देखूँगा कि वो कहाँ अटकते हैं। [बच्चे का नाम] ने कहा कि वो भी आज़माना चाहेगा/चाहेगी। क्या आपकी इजाज़त है? आप साथ बैठें तो सबसे अच्छा। अगर आप नहीं आ पाएँ, तो पहले आपकी लिखित मंज़ूरी चाहिए होगी। कोई रिकॉर्डिंग नहीं होगी, बच्चे से कोई फ़ोन नंबर या जानकारी नहीं लूँगा, और ऐप में वो सिर्फ़ नकली नाम डालेगा/डालेगी। कोई भी सवाल हो तो ज़रूर पूछिए।

---

## 3. Consent

### 3a. Adults (18+): read aloud before you start

Tick the boxes on the notes sheet as you go.

**English**
> Before we start, a few things. This takes about 30 minutes. I'm testing the app, not you, so if you get stuck, that's the app's fault and it's exactly what I need to see.
> I'll write notes on paper. They won't have your name on them, just a code like R1. I won't write down your number or anything else about you.
> When the app asks for names, please make them up. Don't use real people.
> I won't record anything unless you say yes. *[Only if you want a recording:]* Can I record just the phone's screen, so I can see later where you got stuck? Not your face, and the microphone stays off. I'll delete it within a week of writing my notes. It's completely fine to say no.
> I might share what you said with my team without your name. If there's anything you'd rather I didn't share, just tell me.
> You can stop at any time or skip anything. OK to start?

**हिन्दी**
> शुरू करने से पहले दो-तीन बातें। इसमें करीब आधा घंटा लगेगा। मैं ऐप को टेस्ट कर रहा हूँ, आपको नहीं। कहीं अटकें तो कमी ऐप की है, और मुझे यही तो देखना है।
> मैं काग़ज़ पर नोट्स लिखूँगा। उनमें आपका नाम नहीं होगा, बस R1 जैसा एक कोड। आपका नंबर या आपके बारे में और कुछ नहीं लिखूँगा।
> ऐप में जहाँ भी नाम माँगे, कोई भी बनावटी नाम डाल दीजिए, असली लोगों के नहीं।
> आपकी हाँ के बिना कोई रिकॉर्डिंग नहीं होगी। *[सिर्फ़ अगर रिकॉर्डिंग चाहिए:]* क्या मैं सिर्फ़ फ़ोन की स्क्रीन रिकॉर्ड कर लूँ, ताकि बाद में देख सकूँ कि आप कहाँ अटके? आपका चेहरा नहीं आएगा और माइक बंद रहेगा। नोट्स लिखने के बाद एक हफ़्ते के अंदर डिलीट कर दूँगा। मना करना बिल्कुल ठीक है।
> आपकी कही बातें मैं अपनी टीम को बता सकता हूँ, पर आपके नाम के बिना। कोई बात आप नहीं चाहते कि आगे जाए, तो बस बता दीजिए।
> आप कभी भी रुक सकते हैं, कोई भी चीज़ छोड़ सकते हैं। तो शुरू करें?

### 3b. Under-18s: parent or guardian consent

**Recommendation:** run the first 3 sessions with **adults only**. Add a junior session only after Maya has reviewed this section and the founder agrees. If a junior does take part, all of these rules apply:

1. **No session without the parent.** The parent is either **present for the whole session**, or has **signed the form below beforehand**. A message saying "yes, fine" isn't enough without the form, and verbal agreement on the day only counts if the parent is there.
2. **Not one-to-one in private.** Hold the session in an open place (the clubhouse, beside the nets) with another adult nearby, ideally the parent or the coach.
3. **No contact details from the child.** Don't ask for or note their phone number, social media, school or address. All arranging goes through the parent. If a thank-you or beta invite is due, send it to the parent.
4. **Minimal data:** first name or a code only, and an age band (8–12 or 13–17). No date of birth, no photo.
5. **No recording by default.** Recommended: don't record juniors at all in this round. If the parent explicitly ticks the screen-recording box, record the screen only, with no face and no voice, and delete it within 7 days of writing the notes.
6. **Fake data only.** The child types made-up names, never their own or teammates' names.
7. **Ask the child too.** Even with the parent's yes, if the child says no, goes quiet or seems uncomfortable, stop. No reason needed.
8. Quotes are attributed only as "junior batter, 13–17". Never use their name, club or team.

**Say to the child (English)**
> Your [mum/dad/guardian] said it's OK for you to try this app. I'm testing the app, not you, so there are no wrong answers. If you get stuck, that helps me fix it. You can stop whenever you like, just say so. Want to have a go?

**Say to the child (हिन्दी)**
> तुम्हारे [मम्मी/पापा/अभिभावक] ने हाँ कहा है कि तुम ये ऐप आज़मा सकते हो। मैं ऐप को टेस्ट कर रहा हूँ, तुम्हें नहीं, तो कोई जवाब ग़लत नहीं है। कहीं अटको तो मुझे पता चलेगा क्या ठीक करना है। जब मन करे रुक सकते हो, बस बोल देना। करके देखें?

**Guardian consent form (print it; the parent keeps a copy)**

> **Crick Routes app test: parent or guardian consent**
>
> **What it is:** your child tries a cricket scoring and practice app on the organiser's phone for about 30 minutes, while the organiser watches and takes notes on paper. It's a test of the app, not of your child.
> **Where and when:** ____________________ (an open place with other adults nearby)
> **What we collect:** your child's first name or a code, and an age band. **Nothing else from your child**: no phone number, email, school, photo or social media. Notes use a code, not a name. Your child types only made-up names into the app.
> **Recording:** none, unless you tick the box below. If you do, the phone's **screen only** is recorded, with no face or voice, and it's deleted within 7 days of writing up the notes.
> **Stopping:** your child can stop at any time, and so can you. You can ask for the notes to be deleted at any time by contacting the organiser.
>
> Child's first name (or code): ________  Age band: ☐ 8–12 ☐ 13–17
> ☐ I agree that my child can take part.
> ☐ I will be present. **or** ☐ I can't be present, and I give written consent for the session at the place and time above.
> ☐ (optional) I agree to **screen-only** recording, deleted within 7 days of the notes being written. *(Leave blank for no recording.)*
>
> Parent or guardian name: ____________ Relationship: ________
> Signature: ____________ Date: ________
> Organiser: Ankush Choudhary, Crick Routes. Contact: ____________ *(the organiser's own number)*

**अभिभावक की सहमति (हिन्दी)**

> **Crick Routes ऐप टेस्ट: माता-पिता / अभिभावक की सहमति**
>
> **क्या है:** आपका बच्चा आयोजक के फ़ोन पर करीब 30 मिनट एक क्रिकेट स्कोरिंग और प्रैक्टिस ऐप चलाकर देखेगा। आयोजक देखेंगे और काग़ज़ पर नोट्स लेंगे। ये ऐप का टेस्ट है, आपके बच्चे का नहीं।
> **कहाँ और कब:** ____________________ (खुली जगह, जहाँ और बड़े लोग भी मौजूद हों)
> **हम क्या लेंगे:** बच्चे का पहला नाम या एक कोड, और उम्र का दायरा। **बच्चे से और कुछ नहीं:** न फ़ोन नंबर, न ईमेल, न स्कूल, न फ़ोटो, न सोशल मीडिया। नोट्स में नाम नहीं, कोड लिखा जाएगा। ऐप में बच्चा सिर्फ़ बनावटी नाम डालेगा।
> **रिकॉर्डिंग:** कोई नहीं, जब तक आप नीचे वाला बॉक्स न चुनें। चुनें तो सिर्फ़ **फ़ोन की स्क्रीन** रिकॉर्ड होगी, चेहरा या आवाज़ नहीं, और नोट्स लिखने के 7 दिन के अंदर डिलीट कर दी जाएगी।
> **रुकना:** बच्चा जब चाहे रुक सकता है, और आप भी उसे रोक सकते हैं। नोट्स डिलीट करवाने के लिए आप कभी भी आयोजक से कह सकते हैं।
>
> बच्चे का पहला नाम (या कोड): ________  उम्र: ☐ 8–12 ☐ 13–17
> ☐ मैं अपने बच्चे को इसमें हिस्सा लेने की इजाज़त देता/देती हूँ।
> ☐ मैं वहाँ मौजूद रहूँगा/रहूँगी। **या** ☐ मैं नहीं आ पाऊँगा/पाऊँगी, और ऊपर लिखी जगह और समय के लिए लिखित सहमति देता/देती हूँ।
> ☐ (वैकल्पिक) मैं सिर्फ़ **स्क्रीन रिकॉर्डिंग** की इजाज़त देता/देती हूँ, जो नोट्स लिखने के 7 दिन में डिलीट होगी। *(रिकॉर्डिंग नहीं चाहिए तो ख़ाली छोड़ दें।)*
>
> माता-पिता / अभिभावक का नाम: ____________ रिश्ता: ________
> हस्ताक्षर: ____________ तारीख़: ________
> आयोजक: अंकुश चौधरी, Crick Routes। संपर्क: ____________

---

## 4. Session script (30 minutes)

**Your job:** watch, don't teach. If they ask "what do I press?", say *"What would you try?"* / *"आप क्या दबाते?"*. Only step in if they've been stuck for **3 minutes** on one task. Then mark it **partial** or **no** and move on.

| Time | Part |
|---|---|
| 0–3 min | Consent (section 3), phone setup, text size |
| 3–6 min | Warm-up |
| 6–25 min | The 7 tasks (about 2–3 minutes each) |
| 25–30 min | CricHeroes question and wrap-up |

### Warm-up (3 min)
- **EN:** Tell me about your cricket right now: where, how often, what format? Who scores your matches, and how?
- **HI:** आजकल आपकी क्रिकेट कैसी चल रही है? कहाँ खेलते हैं, कितनी बार, कौन-सा फ़ॉर्मेट? आपके मैच की स्कोरिंग कौन करता है, और किस पर?

Then explain thinking aloud:
- **EN:** As you go, please say what you're thinking, like "what's this?" or "I thought this would…". There are no wrong answers.
- **HI:** करते-करते जो भी मन में आए, बोलते रहिए, जैसे "ये क्या है?" या "मुझे लगा ये दबाने से…"। कोई जवाब ग़लत नहीं है।

### The 7 tasks
These are the same tasks as the AI panel. Read each one exactly as written. After each task, ask for an ease score:
- **EN:** From 1 to 5, where 1 is very hard and 5 is very easy, how easy was that?
- **HI:** 1 से 5 में, 1 मतलब बहुत मुश्किल और 5 मतलब बहुत आसान, ये कितना आसान लगा?

| # | English | हिन्दी | What to watch for (from the AI panel) |
|---|---|---|---|
| 1 | Imagine you've got a match today. Set up a new match from scratch: teams, overs, whatever you need. | मान लीजिए आज आपका मैच है। बिल्कुल शुरू से एक नया मैच सेट कीजिए: टीमें, ओवर, जो भी चाहिए। | Does "Score a match" open an old match? Do they get lost in the long form, or miss Start? |
| 2 | Now score one over. It should have a four (and show where it went), a wide and a wicket. | अब एक ओवर की स्कोरिंग कीजिए। उसमें एक चौका हो (और दिखाइए गेंद कहाँ गई), एक वाइड हो और एक विकेट। | The keypad is the best-loved part. Do they find "where did it go?" after the four? |
| 3 | Oops, that four was actually two runs. Fix it. | अरे, वो चौका असल में दो रन था। उसे ठीक कीजिए। | 4 of 5 AI personas struggled here. Can they find the ball? Is the run entry clear, and is there feedback after saving? |
| 4 | Find the wagon wheel for the batter who hit the four, showing where they scored. | जिस बल्लेबाज़ ने चौका मारा, उसका वैगन व्हील ढूँढिए, यानी उसने किधर-किधर रन बनाए। | Do they look on the player profile first? It's only inside the match. |
| 5 | You want to record your batting at nets, or add a video that's already on your phone. Where would you do that? Just show me, don't record. | आपको नेट्स में अपनी बैटिंग रिकॉर्ड करनी है, या फ़ोन में पड़ा कोई वीडियो डालना है। ये कहाँ करेंगे? बस जगह दिखाइए, रिकॉर्ड मत कीजिए। | This was the easiest task (one tap on Analysis). |
| 6 | You want to know what you should practise next. Where would the app tell you? | आप जानना चाहते हैं कि अब आपको किस चीज़ की प्रैक्टिस करनी चाहिए। ऐप में ये कहाँ मिलेगा? | 0 of 5 AI personas found it outside the example session. Note where they look first. |
| 7 | Send this match's scorecard to your team's WhatsApp group. Stop as soon as the share screen appears. Don't send it. | इस मैच का स्कोरकार्ड अपनी टीम के WhatsApp ग्रुप में भेजना है। शेयर वाली स्क्रीन आते ही रुक जाइए, भेजिए मत। | Share is behind "…". **Make sure nothing is actually sent from your phone.** |

If the build in hand has already fixed something (for example after cycles 4a or 4b), still run the task, and note on the sheet that the fix was in this build.

### CricHeroes question and wrap-up (5 min)
1. **EN:** What do you use for scoring now? What would make you switch from CricHeroes to this, and what would stop you?
   **HI:** अभी स्कोरिंग के लिए क्या इस्तेमाल करते हैं? CricHeroes छोड़कर ये ऐप लेने के लिए आपको क्या चाहिए होगा, और क्या चीज़ आपको रोकेगी?
   *(If they don't use CricHeroes, ask about whatever they do use: paper, another app, or nothing.)*
2. **EN:** What was the most annoying moment? And the best one?
   **HI:** सबसे ज़्यादा झुंझलाहट कहाँ हुई? और सबसे अच्छा क्या लगा?
3. **EN:** Overall, from 1 to 5, how easy was the app?
   **HI:** कुल मिलाकर, 1 से 5 में, ऐप कितना आसान लगा?
4. **EN:** Can I quote something you said, without your name? Would you like a beta invite when it's ready?
   **HI:** आपकी कोई बात मैं बिना नाम के आगे बता सकता हूँ? बीटा तैयार होने पर आपको बुलाऊँ?
   *(For juniors, the beta invite goes to the parent.)*

**After they leave:** delete the matches and teams they created, put the text size back, and stop and file any recording. Write up the sheet the same day.

---

## 5. Notes sheet (one per tester; print it)

| Field | |
|---|---|
| Code (R1, R2, R3) · date · place | |
| Adult / junior (age band) · consent ticked ☐ · recording ☐ no ☐ screen only | |
| Phone: founder's iPhone / own Android · build commit | |
| Text size · light / dark / Sunlight · indoors / outdoors | |
| Plays: where, how often, format | |
| Scores with today (CricHeroes / paper / other) | |

| # | Task | Done (yes / partial / no) | Approx. time | Ease 1–5 | Where they hesitated or got stuck (their words) |
|---|---|---|---|---|---|
| 1 | Set up a match | | | | |
| 2 | Score an over (four + where, wide, wicket) | | | | |
| 3 | Fix a wrong ball | | | | |
| 4 | Find a batter's wagon wheel | | | | |
| 5 | Find nets record or import | | | | |
| 6 | Find "what should I practise" | | | | |
| 7 | Share the scorecard (stop at the share screen) | | | | |

| | |
|---|---|
| What would make them switch from CricHeroes | |
| What would stop them | |
| Most annoying moment | |
| Best moment | |
| Overall ease 1–5 | |
| Quote they're happy to share (no name) | |
| Beta invite? (for juniors: via the parent) | ☐ yes ☐ no |

Counting taps exactly is hard by eye. Skip it unless you have a screen recording.

---

## 6. Getting the app onto testers' phones

### iPhone: your phone, in person
- Without a paid Apple Developer account there's no TestFlight or ad hoc install link, so **iPhone testers use your iPhone**, with you there.
- Use a **standalone build** that doesn't need the Mac or Metro (checklist item 2). With free Apple ID signing it expires after about 7 days, so reinstall it the week of the sessions.
- A paid Apple Developer membership would allow TestFlight later. It costs money, so it's the founder's decision. It isn't needed for these 3 sessions.

### Android: preview APK by link (needs your approval)
- `mobile/eas.json` has a `preview` profile: internal distribution, `buildType: apk`, channel `preview`. Building it means running something like `eas build --platform android --profile preview` **in Expo's cloud**. **That needs the founder's yes.** Check your Expo plan first, because builds may count against a quota or cost money. Nothing has been built for this kit.
- When the build finishes, EAS gives an install link. **Send it one-to-one** to that tester only, never to a group, and don't post it anywhere public.
- The tester has to allow "install unknown apps" for their browser. Walk them through it in person if you can.
- The app runs on **their** phone, so remind them to use fake names only, and tell them how to uninstall afterwards if they want to.
- **₹0 alternative:** if you'd rather not do a cloud build, the Android tester can use an Android phone you have with the locally built APK (HANDOFF.md mentions a debug-signed standalone APK), or join a session on your iPhone. Ask Quinn or Dev about a local build, and keep in mind that native builds load the Mac heavily.

---

## 7. Logging results into `docs/USABILITY_PANEL_2026-10.md`

After all 3 sessions, add a new section to [USABILITY_PANEL_2026-10.md](../USABILITY_PANEL_2026-10.md). You can do it yourself or ask Kabir to, from your sheets. **Don't overwrite the AI results.** Keep them side by side, and label each one clearly.

1. **Raw notes:** type each sheet into `docs/usability/2026-10/real/R1.md`, `R2.md` and `R3.md`. Use **codes only**: no names, numbers, clubs or schools. Keep the paper sheets and consent forms yourself, not in the repo. Delete any recordings within 7 days of writing up.
2. **Add this section** under "Scores":

   ```markdown
   ## Real-player sessions (founder, <dates>)
   **Build:** <commit> on <device>. Three in-person sessions, notes on paper, <n> screen recordings (deleted after write-up).

   | Code | Who | Phone and text size | Tasks fully done | Overall |
   |---|---|---|---|---|
   | R1 | club batter, adult | founder's iPhone, default | x of 7 | x / 5 |

   | # | Task | AI panel avg | Real avg (n=3) | Real players' words |
   |---|---|---|---|---|
   | 1 | Set up a match | 2.4 | | |
   | 2 | Score an over | 3.4 | | |
   | 3 | Fix a wrong ball | 2.0 | | |
   | 4 | Wagon wheel | 2.6 | | |
   | 5 | Nets record/import | 4.4 | | |
   | 6 | What to practise | 1.4 | | |
   | 7 | Share the scorecard | 3.2 | | |

   **Switching from CricHeroes:** <what would make them switch, and what would stop them, in their words>
   ```
3. **Update "Top 10 friction points":** in the "Who hit it" column, add the real count next to the AI count, for example "4/5 AI · 2/3 real". If real players hit a problem the AI panel missed, add it as a new row marked *(real players only)*.
4. **Say what changed:** add one or two lines under "Recommendation for cycle 4" covering anything the real sessions confirm, contradict or add. Three people is a small sample, so describe it as a signal, not proof.
5. Send a short summary to Kabir for `docs/MARKET.md`, especially the CricHeroes answers.
