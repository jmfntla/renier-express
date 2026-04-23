# Renier Express — Master Project Context File

**Full Title:** Renier Express: A Mobile-Based Scheduled and Batch Delivery Management Platform for Medium-Scale Delivery Services  
**Project Code Name:** RenRoute  
**Date:** April 16, 2026  
**Version:** 4.0

---

## 0. How to Use This File

This file is the single source of truth for the Renier Express capstone project. Feed it into any Claude conversation to restore full project context. It covers the client, the problem, the proposed system, technical architecture, documentation status, deployment strategy, panel feedback, and open items.

When this file conflicts with any other document, this file takes precedence unless the user explicitly states otherwise.

**Changes from v3.0 to v4.0:** Title changed to mobile-only. Buyer role removed entirely. Web platform removed entirely. Six new features added from panel feedback (B1-B6). Limitations section trimmed. Deployment strategy confirmed as Option A (ship core system first, collect real data during deployment, enable AI in Capstone 2). Timeline updated to reflect final defense date of May 10, 2026.

---

## 1. Team and Advisers

**Proponents (Section 29165, Adamson University CCIT):**

- Neil Jonathan D. Cayetano
- Jahleel Ashter Espoltero
- Justinn Matthew T. Fontanilla
- Janelle Sandra P. Taduran

**Advisers:**

- Dr. Alejandro — Class instructor
- Dr. Tan — Technical adviser

**Client/Beneficiary:**

- Mr. Renier Alvarez — Owner and operator, Renier Express

---

## 2. Academic Structure

**Program:** Two-semester capstone (Capstone 1 then Capstone 2)

**Capstone 1 (current semester):**
- Deliverables: Chapters 1-3 of the capstone paper + 50% working system
- The panel evaluates system design, methodology, literature review, and a demonstrable system with core functionality
- AI features (Prophet, XGBoost) do NOT need to produce trained results. They need to be designed, architecturally present in the UI, and justified in the documentation. AI features will be disabled/gated in the 50% system.

**Capstone 2 (next semester):**
- Continuation of Capstone 1
- Deliverables: Complete system, results chapter, ISO 25010 evaluation, defense of the full product
- AI features activate on real operational data collected during the gap between semesters

**Key Dates:**
- Today: April 16, 2026
- Documentation completion target (Ch1-2 revisions + Ch3): April 20, 2026
- System development: April 21 - May 4, 2026
- Defense preparation: May 5 - May 9, 2026
- Capstone 1 final defense: May 10, 2026

**Document Format:**
- Capstone paper: Track 1 ACM SIG Proceedings format, IEEE numbered bracket citations

---

## 3. The Client and the Problem

### 3.1 Who Is Renier Express

Renier Express is an informal, motorcycle-based courier service that operates exclusively within the DCPH (Diecast-Car Collectors of the Philippines) community. It is run by Mr. Renier Alvarez, a DCPH member of approximately 15 years.

- **Origin:** Started during the COVID-19 pandemic when Saturday collector meetups stopped. Mr. Alvarez began doing point-to-point motorcycle deliveries for community members. Continued after restrictions lifted.
- **Team:** 8 riders (including Mr. Alvarez), down from a peak of 10.
- **Volume:** 25-30 deliveries per day at peak across the entire team. Volume is counted per parcel, not per sender.
- **Coverage:** NCR (Metro Manila), Bulacan, Pampanga, Laguna, Rizal, Cavite.
- **Items handled:** Diecast cars, Hot Wheels, Tomica, figures, and toy collectibles only. No perishable goods. No general parcels.
- **Pricing:** Flat rate of 100 pesos per delivery. No per-kilometer calculation.
- **Rider commission:** 50% of the delivery fee (50 pesos per completed delivery).
- **Membership:** Exclusive to DCPH members and collectors.
- **Client interview:** Conducted March 14, 2026 (structured interview with paraphrased transcription on file).
- **Failed delivery protocol:** 3 consecutive failed attempts = returned to sender (confirmed by client).

### 3.2 Current Workflow (Manual, Chat-Based)

1. **Booking:** Seller messages Renier to request a pickup, specifying the day.
2. **Recording:** Renier screenshots each delivery request. At end of day, reviews all screenshots and forwards pickup/delivery details to assigned riders.
3. **Communication:** A group chat is created for each transaction (buyer, seller, rider, Renier) for status updates.
4. **Rider assignment:** Each rider has a permanent coverage area.
5. **Route planning:** Riders plan their own routes based on personal area knowledge.
6. **Sorting:** Two hubs: Bulacan (north) and Makati (south). Renier sorts everything himself at Bulacan. Finding a specific parcel can take 30-40 minutes.
7. **Proof of delivery:** Riders send timestamped photos to the group chat with remarks ("delivered, paid" / "delivered, not paid").
8. **Scheduling:** Future-dated deliveries stored at Bulacan with date noted. Items occasionally get overlooked.

### 3.3 Pain Points Identified

- No centralized booking: everything is screenshots and forwarded messages
- No systematic batching: rider areas are fixed, not data-driven
- No optimized routing: riders rely on gut feel
- No structured notifications: group chats per transaction, messages get missed
- No tracking system: timestamped photos in chat are the only record
- Parcel locating at the Bulacan hub takes up to 30 minutes
- Missed messages lead to customer cancellations
- No analytics or demand visibility

---

## 4. The Proposed System (POST-PANEL FEEDBACK)

### 4.1 What Renier Express (the platform) Does

A **mobile-only** platform that replaces the chat-based workflow with a structured delivery management system. The system serves **three user roles** within the DCPH community.

**Core pipeline (ships as 50% working system for Capstone 1):**

1. **Membership-gated registration** — Two verification pathways. Primary: registrant uploads a valid DCPH collector ID, admin reviews and approves. Secondary: admin generates a unique, expiring invite link sent via Facebook Messenger.
2. **Digitized booking lifecycle** — Members submit delivery requests through the mobile app. Each booking gets a unique delivery reference code. Members may also submit an intra-day booking for insertion into an active batch, provided that adding the order delays the remaining stops by no more than 30 minutes. If the delay exceeds 30 minutes, the order is auto-deferred to the next batch cycle.
3. **Hub-catchment pre-filter** — At the admin-configurable daily cutoff (default approximately 8:00 PM), each booking is assigned to the nearest sorting hub (Bulacan or Makati) based on drop-off coordinates.
4. **DBSCAN geographic clustering** — Orders within each hub pool are clustered into delivery batches using **location as the primary qualifier**, with **time window preferences and delivery count as secondary qualifiers**. Each batch has admin-configurable minimum and maximum order counts. Single-order batches are not permitted. Outlier orders are folded into the nearest appropriate batch or flagged for manual admin assignment. Admin can manually create, edit, split, merge, or move orders between batches.
5. **Zone-based rider assignment** — Each batch maps to a rider based on pre-assigned coverage zones. System suggests assignment; admin confirms or overrides.
6. **OR-Tools VRP route optimization** — Once a batch is assigned, OR-Tools solves the Vehicle Routing Problem to determine optimal stop sequence. Riders may rearrange stops based on their own judgment.
7. **Event-driven status tracking** — 13 delivery statuses: Order Placed, Confirmed, Batched, Assigned, Picked Up, In Transit, Arrived at Hub (optional), Out for Delivery, Delivered, Failed Attempt, Rescheduled, Returned to Sender, Cancelled. After 3 consecutive failed attempts, the order is automatically marked as Returned to Sender.
8. **Real-time GPS rider tracking (Out for Delivery only)** — When an order reaches the Out for Delivery status, the system activates real-time GPS tracking of the assigned rider. Visible to the admin and the member who placed the booking. GPS tracking deactivates when the delivery is completed or failed.
9. **Proof of delivery** — Rider captures a photo, written remarks, a timestamp, and a **digital signature from the receiver (e-signature)**.
10. **Push notifications** — Members and riders receive in-app and FCM push notifications at each status change. Admin receives the same with persistent re-alerts for new bookings and rider declines.
11. **Rider earnings display** — Riders view a running earnings display: completed deliveries multiplied by 50% commission of the 100-peso delivery fee (50 pesos per delivery).
12. **Admin analytics dashboard** — Delivery volume, batch efficiency, rider activity, rider earnings, demand forecast trends.

**AI-assisted components (present but gated in Capstone 1, activated in Capstone 2):**

13. **Demand forecasting (R-24)** — Facebook Prophet, trained weekly on historical booking volume. Outputs: forecasted capacity thresholds for booking date picker + demand trend charts on admin dashboard. Evaluation metric: MAPE. In Capstone 1: UI present with data collection progress indicator, not yet trained.
14. **Delivery time estimation (R-25)** — XGBoost, triggered at Out for Delivery. Outputs: estimated delivery window displayed to the member on the tracking screen. Evaluation metrics: % within 30-minute margin + MAE. In Capstone 1: UI present with rule-based placeholder, not yet trained.

**Cold-start / phased deployment strategy:**

- Phase 1: AI features architecturally present but gated behind data sufficiency threshold. System uses rule-based static values.
- Phase 2: Models begin training on real data once minimum thresholds are met.
- Phase 3: Models operate independently. Rule-based fallbacks retired.
- Retraining: Manual, weekly schedule. No automated retraining pipeline.
- Prophet requires several seasons of historical data [Hyndman and Athanasopoulos, 2021].
- XGBoost stabilizes after several hundred to several thousand observations [Silvey et al., 2024].
- Synthetic data was rejected: would reflect encoded assumptions rather than observed patterns, making outputs indefensible.

### 4.2 User Roles

| Role | Description | Notifications |
|------|-------------|---------------|
| **Admin** | Mr. Renier Alvarez. Oversees operations: rider assignment, batch adjustments, member/rider management, analytics. | In-app + FCM push + persistent re-alerts |
| **Member** | Verified DCPH sellers/buyers. Initiate bookings, track status, view history, monitor rider GPS at Out for Delivery. | In-app + FCM push |
| **Rider** | Delivery team. Receive batch assignments, carry out deliveries, capture POD with e-signature, view earnings. | In-app + FCM push |

**REMOVED:** Buyer role (non-member recipients). Panel directed all users must be registered DCPH members. Users funneled into downloading and signing up for the app.

### 4.3 Tech Stack

- **Mobile:** Flutter (sole client interface for all three roles)
- **Backend:** Node.js with NestJS
- **Database and Auth:** Supabase (PostgreSQL, Auth, RLS, Storage, Realtime)
- **Clustering:** DBSCAN (Python microservice or equivalent)
- **Route optimization:** Google OR-Tools (VRP solver)
- **Demand forecasting:** Facebook Prophet (Python) — Capstone 2 activation
- **Delivery time estimation:** XGBoost (Python) — Capstone 2 activation
- **Maps:** Google Maps Platform (address lookup, geocoding, directions, distance matrix)
- **Push notifications:** Firebase Cloud Messaging (FCM)
- **GPS tracking:** Flutter location services, transmitted to backend at Out for Delivery
- **E-signature:** Flutter signature capture package

**REMOVED:** Next.js, Vercel, Semaphore SMS gateway.

### 4.4 Limitations (POST-PANEL FEEDBACK, trimmed per A4)

1. No digital payment processing. Payment acknowledgment at POD is a manual paid/unpaid field. Insurance, claims, and liability tracking are outside scope.
2. Real-time GPS tracking is limited to Out for Delivery status only. All other lifecycle stages use manual status updates.
3. The mobile application provides limited offline functionality. Assigned route lists and delivery details are cached locally so riders can view their stop sequence without connectivity, but status submission, address lookup, map rendering, and route updates require internet.
4. AI components (Prophet, XGBoost) require real operational data. They are gated behind data sufficiency thresholds and activate in Phase 2 of deployment. DBSCAN and OR-Tools are classical algorithms, not machine learning.
5. The system is designed for Mr. Alvarez's specific operational context and is not intended for generalization.
6. All users must have smartphones with stable internet connectivity.

---

## 5. Panel Feedback (Pre-Defense, April 9, 2026)

### Applied Changes

| # | Item | Source | Status |
|---|------|--------|--------|
| A1 | Remove "web" from title and all documentation | Written + Verbal | Applied |
| A2 | Spell out acronyms on first appearance | Written | Applied in revisions |
| A3 | Interconnect statements, no pure citation paragraphs | Written | Applied in revisions |
| A4 | Trim limitations (shorter than scope) | Written + Verbal | Applied |
| B1 | Real-time GPS tracking at Out for Delivery | Written + Verbal | Added to scope |
| B2 | DCPH ID verification + invite link | Written + Verbal | Added to scope |
| B3 | Geo-location as primary batch qualifier | Written + Verbal | Added to scope |
| B4 | E-signature at proof of delivery | Written + Verbal | Added to scope |
| B5 | Rider earnings display | Verbal | Added to scope |
| B6 | Intra-day insertion 30-min delay constraint | Verbal | Added to scope |
| C1 | Remove web application entirely | Written + Verbal | Applied |
| C2 | Remove guest web tracking page | Verbal | Applied (removed entirely) |
| D1 | Justify 3-attempt failed delivery rule | Verbal | Grounded in client protocol |
| D2 | Corporate attire for final defense | Verbal | Noted |

### Decisions Made by Justinn (April 16, 2026)

- C2: Remove guest web tracking page entirely (not kept as conversion funnel)
- D1: 3 attempts = failed delivery, grounded as client operational protocol
- B5: Rider commission is 50% of 100-peso delivery fee = 50 pesos per delivery
- B1: GPS tracking at Out for Delivery visible to admin and booking member only
- Buyer role removed entirely; all users must be registered DCPH members
- B6: Intra-day insertion permitted if adding the order delays remaining stops by max 30 minutes; exceeding = auto-defer to next batch

---

## 6. Documentation Status

### 6.1 Capstone Paper (Track 1 ACM SIG Proceedings)

**Chapter 1** — REVISION IN PROGRESS
- Pre-defense version submitted and defended (April 9, 2026)
- Day 1-2 revisions drafted covering all panel feedback items
- Needs to be finalized and inserted into the docx
- 43 references (including [42] Hyndman and Athanasopoulos 2021, [43] Silvey et al. 2024)

**Chapter 2** — REVISION IN PROGRESS
- Pre-defense version submitted and defended
- Needs targeted edits: remove "buyer" and "web" references from bridge paragraphs
- RRL entries themselves are substantively unchanged
- Chapter 2 intro gap statement needs "mobile platform" instead of "platform"

**Chapter 3** — NOT YET STARTED
- Target completion: April 20, 2026
- Sections: SDLC (Agile/Scrum), Conceptual Diagram, Flow of Existing/Proposed System, Methods of Research, Research Instruments, Technical Background, Prototype Description, Implementation Plan, Implementation Results

**Chapter 4** — Capstone 2 deliverable

### 6.2 Other Documents on File

- **Interview transcription:** paraphrased_transcription.pdf (March 14, 2026 interview with Mr. Alvarez)
- **Panel feedback:** Panel_Feedback_Consolidated.md (the authoritative record of all panel directives)
- **Day 1-2 revisions:** Renier_Express_Day1_Day2_Revisions.md (complete revised text for Chapter 1 sections)

---

## 7. Source Vetting Rules

- **Recency:** Sources for Section 2.4 (Foreign Studies) must be 2020 or later.
- **Type:** Must be journal articles or conference papers (not book chapters) for Section 2.4.
- **Implementation requirement:** Sources in 2.4 must implement the tool being validated, not merely benchmark against it.
- **Approved Section 2.4 lineup:** (2.4.1) Leon Villalba and Gonzalez La Rotta (2022), (2.4.2) Li, Fang and Tang (2022), (2.4.3) Balikos et al. (2025), (2.4.4) Lesmana et al. (2025), (2.4.5) Guo et al. (2021).

---

## 8. 50% Working System (Capstone 1 Deliverable)

### What to build (14 days: April 21 - May 4)

**Must have:**
1. Authentication with DCPH ID upload (B2 primary) + invite link generation (B2 secondary)
2. Admin approval queue for new members
3. Member booking flow (pickup/drop-off, recipient, date, time window, item description)
4. DBSCAN clustering with location-primary / time / count qualifiers (B3)
5. OR-Tools VRP route optimization per batch
6. Rider assignment and route display
7. 13-status delivery lifecycle state machine
8. Proof of delivery: photo + timestamp + e-signature (B4)
9. Real-time GPS tracking at Out for Delivery (B1)
10. FCM push notifications
11. Rider earnings display (B5)
12. Intra-day insertion with 30-min delay check (B6)
13. Admin analytics dashboard (basic)
14. AI placeholder UI (Prophet and XGBoost gated screens with data collection progress)

### What is NOT built for Capstone 1
- Prophet model training and prediction
- XGBoost model training and prediction
- Python microservice for ML models
- Weekly retraining cron
- Data sufficiency threshold logic (beyond a simple counter UI)

---

## 9. Writing Style Rules

- Always "the proponents" in capstone voice (never "we" or "I")
- No em dashes (restructure sentences instead)
- No semicolons
- No contractions
- Spell out all acronyms on first appearance 
- No pure citation stacking: every cited fact must be connected to surrounding sentences with logical transitions

---

## 10. Approach and Working Patterns

- Justinn acts as the approver/decision-maker on all source selections and design choices
- Justinn prefers structured, briefing-style outputs over iterative back-and-forth
- The capstone document takes precedence over all other documents
- Source vetting is strict (see Section 7)
- When Claude produces large outputs, Justinn may request clean markdown reproductions

---

## 11. Files to Attach for New Session Context

To give a new Claude session full project context, attach:

1. **This file** (RenierExpress_Master_Context_v4.md) — the single source of truth
2. **Panel_Feedback_Consolidated.md** — the authoritative record of all panel directives with action items
3. **Renier_Express_Day1_Day2_Revisions.md** — the complete revised Chapter 1 text implementing panel feedback
4. **paraphrased_transcription.pdf** — the client interview transcription (needed for Chapter 3 writing and any scope clarifications)
5. **IT-Capstone-Project-12-Documentation-Format-and-Contents-TRACK-1.docx** — the Track 1 template showing required Chapter 3 structure

**Optional but useful depending on the task:**
- The latest capstone docx (for editing existing document XML)
- The Figma prototype guide files (if working on prototype updates)
- The capstone-prose-mimicry skill file at /mnt/skills/user/capstone-prose-mimicry/SKILL.md (if drafting new prose sections)

3. Methodology, Results, and Discussion
    3.1 Requirement Analysis
        3.1.1 SDLC
        3.1.2 Conceptual Paradigm
    3.1.3 Flow of Existing System
        3.1.3.1 Flowchart of Existing System
        3.1.3.2 DFD of Existing System
    3.1.4 Flow of the Proposed System
        3.1.4.1 Flowchart of the Proposed System
        3.1.4.2 DFD of Proposed System
    3.2 Requirement Documentation
        3.2.1 Methods of Research
        3.2.2 Research Instruments
    3.3 Technical Background
        3.3.1 Product Description
        3.3.2 Economic Use of the Product
        3.3.3 User Requirements
        3.3.4 System Requirements
    3.4 Development and Testing
