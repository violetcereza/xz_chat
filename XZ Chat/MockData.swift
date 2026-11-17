//
//  MockData.swift
//  XZ Chat
//
//  Offline sample conversations, used when ZulipConfig.useMockData is true
//  (and by SwiftUI previews). Timestamps are generated relative to "now",
//  and topics are interleaved by time so the channel feed looks realistic.
//

import Foundation

enum MockData {
    struct Entry {
        let channel: String
        let message: Message
    }

    private typealias Line = (sender: String, text: String)

    private struct Script {
        let channel: String
        let topic: String
        let startHoursAgo: Double
        let endHoursAgo: Double
        let lines: [Line]
    }

    // MARK: Public data

    static let currentUserName = "Violet Clarkberg"
    static let currentUserID = 99

    static let channels: [Channel] = [
        Channel(stream_id: 1, name: "everbody", color: "#76ce90"),
        Channel(stream_id: 2, name: "Yule 2026", color: "#f9e591"),
    ]

    static let entries: [Entry] = build()

    static func topics(in channelID: Int) -> [Topic] {
        guard let name = channels.first(where: { $0.stream_id == channelID })?.name else { return [] }
        return topics(forChannelNamed: name, in: entries)
    }

    static func topics(forChannelNamed name: String, in entries: [Entry]) -> [Topic] {
        var maxID: [String: Int] = [:]
        for e in entries where e.channel == name {
            let t = e.message.subject ?? ""
            maxID[t] = max(maxID[t] ?? 0, e.message.id)
        }
        return maxID.map { Topic(name: $0.key, max_id: $0.value) }
            .sorted { $0.max_id > $1.max_id }   // most recent first, like Zulip
    }

    // MARK: Builder

    private static func build() -> [Entry] {
        let now = Int(Date().timeIntervalSince1970)
        var senderIDs: [String: Int] = ["Notification Bot": 1]
        func id(for name: String) -> Int {
            if let existing = senderIDs[name] { return existing }
            let next = 10 + senderIDs.count
            senderIDs[name] = next
            return next
        }

        var raw: [(seq: Int, channel: String, topic: String, sender: String, text: String, ts: Int)] = []
        var seq = 0
        for s in scripts {
            let n = s.lines.count
            for (i, line) in s.lines.enumerated() {
                let frac = n > 1 ? Double(i) / Double(n - 1) : 1
                let hoursAgo = s.startHoursAgo + (s.endHoursAgo - s.startHoursAgo) * frac
                let jitter = ((i * 37) % 11) * 60
                let ts = min(now, now - Int(hoursAgo * 3600) + jitter)
                raw.append((seq, s.channel, s.topic, line.sender, line.text, ts))
                seq += 1
            }
        }
        raw.sort { ($0.ts, $0.seq) < ($1.ts, $1.seq) }

        return raw.enumerated().map { index, r in
            Entry(channel: r.channel,
                  message: Message(id: index + 1,
                                   sender_full_name: r.sender,
                                   sender_id: id(for: r.sender),
                                   content: r.text,
                                   timestamp: r.ts,
                                   subject: r.topic,
                                   avatar_url: nil))
        }
    }

    // MARK: Scripts

    private static let scripts: [Script] = [
        Script(channel: "everbody", topic: "signups",
               startHoursAgo: 480, endHoursAgo: 3, lines: signups),
        Script(channel: "everbody", topic: "general chat",
               startHoursAgo: 52, endHoursAgo: 1.5, lines: generalChat),
        Script(channel: "everbody", topic: "music sharing",
               startHoursAgo: 200, endHoursAgo: 6, lines: musicSharing),
        Script(channel: "everbody", topic: "possible indoor location",
               startHoursAgo: 120, endHoursAgo: 4, lines: indoorLocation),
        Script(channel: "Yule 2026", topic: "volunteer roles",
               startHoursAgo: 90, endHoursAgo: 0.5, lines: volunteerRoles),
    ]

    private static let signups: [Line] = [
        "Rowan Fields", "Ines Carvalho", "Theo Brandt", "Mei-Ling Zhou", "Caleb Ostrander",
        "Noor Haddad", "Beatriz Souza", "Finn Lindqvist", "Amara Okoye", "Jun Takeda",
        "Delphine Aubert", "Gus Pemberton", "Salma Rahimi", "Oskar Dahl", "Lucía Ferrer",
        "Wren Callahan", "Kofi Mensah", "Isolde Hartmann",
    ].enumerated().map { i, name in
        let text = i % 5 == 4
            ? "**\(name)** just signed up. That's \(i + 20) people in the org now. 🎉"
            : "**\(name)** just signed up."
        return ("Notification Bot", text)
    }

    private static let generalChat: [Line] = [
        ("Jo Reyes", "ugh, opening shift at Starbucks tomorrow. alarm is set for 3:45am"),
        ("Marcus Webb", "that's basically my normal wake up for the shop lol. first shift starts at 5"),
        ("Jo Reyes", "what do you even make at the shop these days?"),
        ("Marcus Webb", "this week it's a run of 200 aluminum brackets for some agricultural sprayer. boring but it pays"),
        ("Priya Nair", "wait Jo do you get free drinks?"),
        ("Jo Reyes", "partner perk, yes. one free drink per shift plus a bag of coffee a week"),
        ("Priya Nair", "that's actually a great deal"),
        ("Tomás Alvarez", "Marcus is the lathe the big one with the chuck that looks like a dinner plate?"),
        ("Marcus Webb", "that's the Haas. I've mostly been on the manual Bridgeport lately, my boss likes us to keep our hands in"),
        ("Hana Kim", "I keep hearing Starbucks has new cold foam flavors. Jo is it as chaotic as it sounds"),
        ("Jo Reyes", "the cold foam is the bane of my existence. mobile orders stack up at 8am and the screen just turns red"),
        ("Tomás Alvarez", "does the red screen mean something"),
        ("Jo Reyes", "it means we are behind. it is always red."),
        ("Marcus Webb", "we have a similar thing, there's a job board in the shop and anything past due gets a red magnet"),
        ("Hana Kim", "lol the red magnet energy"),
        ("Marcus Webb", "had a scary moment yesterday, a part came out 0.030 off because someone forgot to zero the tool offset"),
        ("Priya Nair", "is that bad"),
        ("Marcus Webb", "for a $4 bracket, no. for the $900 part next to it, extremely"),
        ("Jo Reyes", "meanwhile a guy ordered a 'quad venti upside down caramel macchiato, extra hot, no foam, oat milk, in a tall cup'"),
        ("Tomás Alvarez", "a TALL cup?? how"),
        ("Jo Reyes", "I just nodded. some battles are not worth fighting at 7:30am"),
        ("Hana Kim", "ok different topic: are we doing a call this week to talk about Yule?"),
        ("Priya Nair", "I can do thursday evening"),
        ("Jo Reyes", "thursday works after 6. I'm closing wednesday so I'll be dead tired but present"),
        ("Marcus Webb", "thursday is fine, I get off at 3:30"),
        ("Marcus Webb", "also does anyone know a good deburring tool for small stuff? mine is dying"),
        ("Tomás Alvarez", "the Noga ones are good I think"),
        ("Marcus Webb", "yeah Noga is the gold standard but it's like $40 for the handle alone"),
        ("Hana Kim", "my uncle ran a machine shop for 30 years and swore by a pocket knife and patience"),
        ("Marcus Webb", "lol that is also completely valid"),
        ("Jo Reyes", "update: someone just left a $20 tip on a $3 drip coffee. faith restored"),
        ("Priya Nair", "love that"),
        ("Tomás Alvarez", "is it weird that I find the whole coffee-shop-vs-machine-shop contrast kind of poetic"),
        ("Marcus Webb", "we both spend all day making something precise out of raw materials"),
        ("Jo Reyes", "except mine is gone in 15 minutes"),
        ("Marcus Webb", "mine goes in a tractor for 20 years"),
        ("Hana Kim", "ok that's a good one"),
        ("Jo Reyes", "Marcus, bring a bracket to the Yule thing. I'll bring the cold foam. we'll compare."),
        ("Marcus Webb", "deal"),
    ]

    private static let musicSharing: [Line] = [
        ("Tomás Alvarez", "starting us off, this has been on repeat all week: https://soundcloud.com/nightbus-tapes/slow-lantern"),
        ("Hana Kim", "oh that's lovely. reminds me of old ambient tape stuff"),
        ("Priya Nair", "sharing a wintery one: https://soundcloud.com/halfmoon-choir/frost-on-the-windowsill"),
        ("Jo Reyes", "ok that goes on the Yule playlist immediately"),
        ("Marcus Webb", "I have no taste but this dub mix is great for running the mill: https://soundcloud.com/lowend-theory-sound/basement-dub-vol-3"),
        ("Tomás Alvarez", "no taste?? that bassline is great"),
        ("Hana Kim", "full live set from last year, 90 min: https://soundcloud.com/ember-and-ash-collective/winter-solstice-sessions"),
        ("Priya Nair", "oh I was at that one!! it was in a church basement and the radiators clanked the whole time"),
        ("Hana Kim", "the clanking is on the recording. you can hear it at 41:00"),
        ("Jo Reyes", "okay somebody make a collaborative playlist so we're not just scrolling this thread"),
        ("Tomás Alvarez", "made one: https://soundcloud.com/tomas-alvarez-sounds/sets/yule-2026-collab"),
        ("Jo Reyes", "adding Frost on the Windowsill now"),
        ("Marcus Webb", "can we keep at least a few upbeat ones. last year was a lot of sad accordion"),
        ("Priya Nair", "sad accordion is a vibe, Marcus"),
        ("Marcus Webb", "it is a vibe for the first hour"),
        ("Hana Kim", "upbeat nomination: https://soundcloud.com/brightwater-ceilidh/kettle-drum-jig"),
        ("Jo Reyes", "YES. dancing music"),
        ("Tomás Alvarez", "+1, adding it. also found this one, very good for setup/teardown: https://soundcloud.com/sundial-bureau/loading-dock-funk"),
        ("Marcus Webb", "ha, I'll second anything with 'loading dock' in the title"),
        ("Priya Nair", "playlist is at 14 tracks, about 52 minutes. keep em coming"),
    ]

    private static let indoorLocation: [Line] = [
        ("Hana Kim", "ok let's start collecting indoor options in case the weather forecast is bad again. December outdoors is a gamble"),
        ("Priya Nair", "I looked at four places this week. want me to post notes?"),
        ("Hana Kim", "please"),
        ("Priya Nair", "**1. Foundry Hall**: converted brick foundry, ~220 cap, very cool space, $1,400 for the night. Big radiators, high ceilings so heating is iffy"),
        ("Priya Nair", "**2. Mill Street Grange**: ~150 cap, stage + full kitchen, $600. Dated but charming, wood floors"),
        ("Priya Nair", "**3. Eastside Library community room**: ~60 cap, free for nonprofits, but no alcohol and we'd be out by 9pm"),
        ("Priya Nair", "**4. St. Brendan's parish hall**: ~180 cap, kitchen, $450 donation, they want an insurance rider"),
        ("Marcus Webb", "Foundry Hall is my favorite on vibes alone. is the floor concrete?"),
        ("Priya Nair", "polished concrete. cold, but good for dancing. we'd want rugs near the food area"),
        ("Tomás Alvarez", "how's the sound in there? brick + concrete sounds like an echo chamber"),
        ("Priya Nair", "echoey when empty, apparently fine once there are 100+ people. the manager said bands love it"),
        ("Hana Kim", "what's the headcount we're expecting? last year was ~110 right?"),
        ("Jo Reyes", "110 and we were shoulder to shoulder in that church basement. I'd want 150+ this year"),
        ("Hana Kim", "so Eastside Library is out. too small and no drinks"),
        ("Priya Nair", "agreed, keeping it on the list as a backup for a smaller daytime kids event"),
        ("Marcus Webb", "Grange is cheap. what's the catch?"),
        ("Priya Nair", "no real catch, parking is a gravel lot for ~40 cars and there are three steps at the front door. there's a side ramp but it's a bit of a hike around"),
        ("Hana Kim", "accessibility is important to me. can someone confirm the ramp route is actually usable?"),
        ("Jo Reyes", "I can swing by on my day off tomorrow and look. I'll take photos"),
        ("Priya Nair", "thank you Jo. also ask about the heating, the listing says 'forced air' but no details"),
        ("Tomás Alvarez", "Foundry has a freight elevator and a ground-level entrance, so accessibility is better there"),
        ("Priya Nair", "true. and they have a loading dock which would make setup way easier"),
        ("Marcus Webb", "the loading dock would be a godsend. our PA gear alone is like 200 lbs"),
        ("Hana Kim", "what about the St. Brendan's insurance rider? how much?"),
        ("Priya Nair", "they said about $150 for a one-day event policy. we'd need it for Foundry too"),
        ("Hana Kim", "ok so true cost: Foundry ~$1,550, Grange ~$750, St. Brendan's ~$600"),
        ("Tomás Alvarez", "what's our budget this year?"),
        ("Hana Kim", "~$2,000 for venue + insurance, with the rest going to food and sound"),
        ("Jo Reyes", "then Foundry eats nearly the whole budget. that stresses me out a bit"),
        ("Marcus Webb", "could we do a $5 sliding scale at the door to offset?"),
        ("Hana Kim", "that's been discussed before, some people felt it changes the vibe. let's put it on the next call agenda"),
        ("Priya Nair", "I can ask Foundry about a nonprofit rate. worst they say is no"),
        ("Tomás Alvarez", "also fire code: Foundry says max 220 but that includes staff and performers"),
        ("Priya Nair", "good catch. I'll ask for the exact number in writing"),
        ("Jo Reyes", "ok Grange visit done early, ramp is fine, a little steep but wide. heat is a huge old furnace, it was warm in there. photos in the album"),
        ("Hana Kim", "thanks Jo!! that's really helpful. leaning toward Foundry if the nonprofit rate comes through, Grange as the fallback"),
    ]

    private static let volunteerRoles: [Line] = [
        ("Hana Kim", "ok moving volunteer planning into its own topic. goal: figure out the roles we need so we can open signups this weekend"),
        ("Dana Whitfield", "I'm happy to coordinate volunteers again this year. last year the spreadsheet got messy so I'd like to start fresh"),
        ("Hana Kim", "that would be amazing, thank you Dana"),
        ("Dana Whitfield", "draft role list: setup crew, door/check-in, kitchen, sound/AV, decor, kids' corner, first aid, cleanup. anything missing?"),
        ("Priya Nair", "greeters? someone to welcome people and point them to coats/food/restrooms"),
        ("Dana Whitfield", "yes, I'll fold greeters into door/check-in but make it two separate shifts"),
        ("Marcus Webb", "I can do setup and sound. I have a PA and a mixer in my truck already"),
        ("Sam Okafor", "I'll co-run sound with Marcus. I can do a soundcheck at the venue the day before if we get access"),
        ("Hana Kim", "access depends on the venue contract, I'll know more after Priya hears back"),
        ("Jo Reyes", "kitchen: I can lead if someone else is cooking. I'm not the best cook, but I'm very good at running a line"),
        ("Dana Whitfield", "perfect, Jo = kitchen lead. we'll need a food safety person too, someone with a handler's card"),
        ("Ellis Moreau", "I have a food handler's card. I can be the safety person but I'd rather not be on the line all night"),
        ("Jo Reyes", "that works, you float and check temps, I'll run service"),
        ("Dana Whitfield", "how many volunteers do we need total? rough guess"),
        ("Hana Kim", "for ~150 guests I'd say 25-30 across the night, with shifts of 2-3 hours"),
        ("Dana Whitfield", "ok so about 3 shifts: setup (2pm-5pm), event (5pm-11pm, split into two halves), cleanup (11pm-1am)"),
        ("Marcus Webb", "setup should start earlier if we're hauling gear, 1pm"),
        ("Dana Whitfield", "noted, setup starts 1pm"),
        ("Ellis Moreau", "kids' corner: I'd like to run a craft table, paper lanterns maybe. I'd need two helpers and a budget of ~$60"),
        ("Hana Kim", "approved. keep the receipts"),
        ("Priya Nair", "decor crew, I can lead. I was thinking string lights and evergreen boughs, nothing flammable near the stage"),
        ("Sam Okafor", "if we're at Foundry, bring extension cords with heavy gauge, the outlets are far apart"),
        ("Priya Nair", "good point, adding to the supply list"),
        ("Dana Whitfield", "first aid: do we have anyone certified?"),
        ("Tomás Alvarez", "I have a current CPR/First Aid card. I can do the first 3 hours, someone else needs the second half"),
        ("Ellis Moreau", "I can take the second half if my food safety duties are light"),
        ("Dana Whitfield", "let's not double up. I'll ask in #everbody for another first aid volunteer"),
        ("Hana Kim", "should we do a quick volunteer orientation? 20 min at the start of setup"),
        ("Dana Whitfield", "yes. I'll write a one-pager with each role, who to ask, and the emergency plan"),
        ("Jo Reyes", "and a note about no one working more than ~4 hours without a break and a meal. last year people were running on fumes"),
        ("Dana Whitfield", "love that. adding a 'take care of yourself' line right at the top"),
        ("Priya Nair", "will volunteers get a drink ticket or something? small thank-you"),
        ("Hana Kim", "yes: two tickets plus first dibs on leftovers"),
        ("Marcus Webb", "first dibs on leftovers is the real incentive"),
        ("Dana Whitfield", "ok, I'll build the signup sheet tonight and share it here tomorrow morning. please sanity check the roles before I post"),
    ]
}
