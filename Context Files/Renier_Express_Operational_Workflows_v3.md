# Renier Express — Operational Workflow Document

**Project:** Renier Express: A Web and Mobile-Based Scheduled and Batch Delivery Management Platform  
**Client:** Mr. Renier Alvarez  
**Prepared by:** Cayetano, Espoltero, Fontanilla, Taduran  
**Date:** April 2026  
**Version:** 3.0

---

## 1. Document Purpose

This document defines the end-to-end operational workflows and business processes of Renier Express as implemented through the proposed platform. It covers all process flows across all user roles (Admin, Member, Rider), from order creation through proof of delivery, including the supporting processes of member verification, hub operations, batch clustering, route optimization, notifications, and AI-assisted components.

This document serves as the authoritative reference for system behavior and is intended to support Chapter 3 documentation, Figma prototype design, and development planning.

---

## 2. Organizational Context

### 2.1 Business Profile

Renier Express is an informal motorcycle-based courier service operating within the Diecast Car Collectors of the Philippines (DCPH) community. The service handles exclusively diecast cars, Hot Wheels, Tomica, figures, and toy collectibles. General parcels and perishable goods are not accepted.

The service originated during the COVID-19 pandemic when DCPH Saturday meetups were suspended. Mr. Renier Alvarez began offering point-to-point delivery at a flat rate so collectors could continue trading. After restrictions eased, the service continued and expanded.

### 2.2 Coverage Area

The service covers NCR (Metro Manila), Bulacan, Pampanga, Laguna, Rizal, and Cavite.

### 2.3 Operational Scale

At current capacity, the team consists of 8 riders (including Mr. Alvarez) handling approximately 25 to 30 deliveries per day across the entire team. Volume is counted per seller transaction: one sender shipping five parcels counts as five separate orders.

### 2.4 Sorting Hubs

Two physical sorting hubs exist:

- **Bulacan Hub (Primary):** Located at Mr. Alvarez's residence. Serves as the primary staging and storage facility. Parcels awaiting future delivery dates are stored here. Mr. Alvarez personally handles all sorting at this location.
- **Makati Hub (Secondary):** A sorting point used for southbound deliveries. Riders bring collected parcels to Makati each morning. Nothing is stored overnight at this location. All parcels are picked up by riders on the same day they arrive.

### 2.5 Rider Compensation

Riders are paid on a commission basis. Higher order volume translates directly to higher rider earnings. Riders use their personal motorcycles and smartphones.

---

## 3. User Roles and Access Levels

### 3.1 Admin (Mr. Renier Alvarez)

The Admin is the owner-operator of Renier Express. There is a single Admin account. The Admin has full system access including member verification, batch management, rider assignment, route review, analytics, demand forecast visibility, and system configuration. The Admin accesses the system through both the mobile app and the web dashboard.

**Responsibilities:**
- Verify and approve new member registrations
- Review and adjust DBSCAN-generated batches
- Confirm or override rider assignments
- Monitor delivery status across all active orders
- Manage rider coverage zone assignments
- Review demand forecast charts and historical demand pattern analytics
- Adjust daily capacity limits for specific dates based on forecast data and operational judgment
- Handle escalations (failed deliveries, rider declines, rescheduled orders)

### 3.2 Member (Verified DCPH Participant)

Members are verified DCPH participants who use the platform to initiate delivery bookings. A Member can act as a sender (requesting a pickup from their location) or as a recipient (receiving a delivery). Members access the system through the mobile app.

**Responsibilities:**
- Submit delivery bookings with pickup and dropoff details
- Track order status through the app
- Receive notifications at each delivery milestone

### 3.3 Rider (Delivery Team)

Riders are employees of Renier Express who carry out the physical pickup and delivery operations. Riders access the system exclusively through the mobile app. Rider features are mobile-only.

**Responsibilities:**
- View assigned daily route (mixed pickup and delivery stops)
- Follow or rearrange the optimized stop sequence based on personal judgment
- Execute pickups (collect parcel from sender, confirm item receipt)
- Execute deliveries (hand parcel to recipient, capture proof of delivery)
- Submit status updates at each stop
- Accept or decline intra-day insertions

---

## 4. Order Lifecycle

### 4.1 Order Definition

An **order** is the confirmed, actionable unit that flows through the system. It represents a single parcel moving from one sender to one recipient. An order has two associated addresses: a **pickup address** (sender location) and a **dropoff address** (recipient location).

A **booking** refers specifically to the act of submitting a delivery request through the platform. Once confirmed, the booking becomes an order.

Each order contributes **two stops** to the routing system, appearing on different days:

- A **pickup stop** on the designated pickup date, at the sender's address
- A **delivery stop** on the scheduled delivery date, at the recipient's address

The pickup date and the delivery date are frequently different. The majority of orders involve a pickup on one day, staging at a hub, and delivery on a future date.

### 4.2 Order Statuses

Each order progresses through the following statuses. Not all statuses are reached for every order.

| Status | Description | Trigger |
|--------|-------------|---------|
| Order Placed | Member has submitted the booking | System, on booking submission |
| Confirmed | System has accepted the order and capacity is available | System, on capacity validation |
| Batched | Order's stop(s) have been assigned to a geographic batch by DBSCAN | System, on batch generation |
| Assigned | Batch has been assigned to a specific rider | Admin confirmation |
| Picked Up | Rider has collected the parcel from the sender | Rider status update |
| In Transit | Parcel is in transit (rider is carrying it, either toward the hub or toward the recipient) | Rider status update |
| Arrived at Hub | Parcel has arrived at a sorting hub for staging (optional, applies to orders with future delivery dates) | Rider status update |
| Out for Delivery | Parcel is out for final delivery to the recipient on the scheduled delivery date | Rider status update |
| Delivered | Parcel has been handed to the recipient with proof of delivery captured | Rider POD submission |
| Failed Attempt | Rider attempted delivery but recipient was unavailable or address was inaccessible | Rider status update |
| Rescheduled | Failed delivery has been rescheduled to a new date (becomes a priority delivery) | Admin or system action |
| Returned to Sender | Parcel is being returned to the sender after repeated failed attempts | Admin action |
| Cancelled | Order has been cancelled before pickup | Member or Admin action |

### 4.3 Order Lifecycle Flow (End-to-End)

**Phase 1: Booking Submission**

1. Member opens the booking form on the mobile app.
2. Member provides: pickup address, dropoff address, recipient name, recipient contact number, item description, preferred pickup date, preferred delivery date, and optional time window preference (morning, afternoon, or evening).
3. The system geocodes both addresses using Google Maps Geocoding API.
4. The system checks capacity for the requested delivery date by comparing confirmed order counts for that date against the admin-adjustable daily capacity limit stored in system configuration.
5. If capacity is available, the order is auto-confirmed. If capacity is exceeded, the system indicates unavailability for that date and the Member selects an alternative.
6. The system generates a unique delivery reference code for the order.
7. The system assigns the order to the nearest sorting hub (Bulacan or Makati) based on dropoff coordinates.
8. Order status: **Order Placed → Confirmed**.

**Phase 2: Batch Generation (Pickup Side)**

9. On the designated pickup date, the system collects all pickup stops scheduled for that day across all confirmed orders.
10. DBSCAN clusters these pickup stops geographically into batches alongside any delivery stops also scheduled for that day (see Section 5.2).
11. Each batch is mapped to a rider based on coverage zone. The system presents a suggested assignment.
12. The Admin reviews the batches and rider assignments. The Admin may create, edit, split, or merge batches and move individual stops between them. The Admin confirms or overrides rider assignments.
13. Order status: **Batched → Assigned**.

**Phase 3: Route Optimization and Rider Dispatch (Pickup Day)**

14. Once the Admin confirms assignments, OR-Tools generates an optimized stop sequence for each rider's batch. The route starts and ends at the rider's assigned hub (depot).
15. The rider receives the optimized route on the mobile app. The route is a single ordered list of stops, each labeled as PICKUP or DELIVERY with the contact person, address, and required action.
16. The rider may rearrange stops based on personal judgment.
17. The rider departs the hub and begins executing the route.

**Phase 4: Pickup Execution**

18. At each pickup stop, the rider collects the parcel from the sender.
19. The rider confirms item receipt on the app (item description verification, optional photo).
20. Order status: **Picked Up → In Transit**.
21. The collected parcel travels with the rider for the remainder of the day.
22. The rider may optionally stop at the hub mid-route to drop off collected parcels. This is a rider-initiated decision, not enforced or suggested by the system. The rider can log a hub stop through a "Hub Stop" action in the app.

**Phase 5: Hub Staging**

23. At the end of the day (or at a mid-route hub stop), the rider returns collected parcels to the assigned hub.
24. The rider updates the status for parcels that have been deposited at the hub.
25. Order status: **Arrived at Hub**.
26. Parcels remain at the hub until their scheduled delivery date.
27. Mr. Alvarez handles physical sorting and staging at the Bulacan hub using his own internal system. Hub inventory management is outside the platform's scope.

**Phase 6: Batch Generation (Delivery Side)**

28. On the scheduled delivery date, the system collects all delivery stops for that day across all staged orders.
29. DBSCAN clusters these delivery stops geographically into batches alongside any pickup stops also scheduled for that day.
30. The same batch review, rider assignment, and route optimization process described in Phases 2 and 3 is repeated for the delivery day's stop pool.
31. The rider loads the delivery parcels from the hub before departure.

**Phase 7: Delivery Execution**

32. The rider follows the optimized route, executing both delivery stops and any pickup stops interleaved in the sequence.
33. At each delivery stop, the rider hands the parcel to the recipient.
34. Order status: **Out for Delivery** (set when the rider departs the hub for delivery runs).
35. The rider captures proof of delivery: a photo, remarks (e.g., "delivered, paid" or "delivered, not paid"), and a timestamp.
36. Order status: **Delivered**.

**Phase 7a: Failed Delivery**

37. If the recipient is not home or the address is inaccessible, the rider updates the status to **Failed Attempt** with remarks.
38. The parcel stays with the rider and is returned to the hub at the end of the day.
39. The order is rescheduled to the next available date. Rescheduled orders become priority deliveries.
40. Order status: **Rescheduled**.
41. If repeated failures occur, the Admin may change the status to **Returned to Sender**.

**Phase 8: Notifications**

42. At each status change, the system sends notifications to the relevant parties:
    - **Member (sender):** In-app notification + FCM push notification
    - **Rider:** In-app notification + FCM push notification
    - **Admin:** In-app notification + FCM push notification + persistent re-alerts for new bookings and rider declines
43. At key delivery milestones (Picked Up, Out for Delivery, Delivered, Failed Attempt), the rider's app provides a **text message shortcut** for notifying recipients who are not registered Members. The shortcut opens the device's native messaging app with the recipient's phone number and a pre-filled message body containing the current delivery status and reference code. The rider taps send to dispatch the message. This is not an automated SMS gateway. The rider initiates each message manually through the shortcut.

---

## 5. Batch Clustering and Route Optimization

### 5.1 Daily Stop Pool

On any given day, the system assembles a pool of all stops scheduled for that day. This pool contains two types of stops drawn from different orders at different lifecycle stages:

- **Pickup stops:** Orders where today is the designated pickup date. The stop location is the sender's address.
- **Delivery stops:** Orders where today is the scheduled delivery date. The stop location is the recipient's address. The parcel has already been picked up on a previous day and is currently staged at a hub.

These stops are from different orders. Today's pickups will become future days' deliveries. Today's deliveries were past days' pickups.

### 5.2 DBSCAN Geographic Clustering

DBSCAN (Density-Based Spatial Clustering of Applications with Noise) clusters all stops in the daily pool by geographic proximity. The clustering is stop-based, not order-based. A single batch may contain a mix of pickup stops and delivery stops that happen to be in the same geographic area.

DBSCAN does not require a predefined number of clusters. The number of batches varies daily depending on order volume and geographic distribution. Stops that do not fit any cluster (noise points) are flagged for manual Admin assignment.

The Admin retains full override capability after DBSCAN generates initial batches. The Admin can create new batches, edit existing ones, split a batch into two, merge two batches into one, and move individual stops between batches.

### 5.3 Hub Assignment

Each order is assigned to the nearest sorting hub (Bulacan or Makati) based on the dropoff coordinates at booking time. This hub assignment determines where the parcel is staged between pickup and delivery. Batches are generated within each hub's stop pool independently.

### 5.4 Rider Assignment

Each rider has a pre-assigned coverage zone (e.g., Las Pinas, Paranaque, Muntinlupa, and Laguna for one rider; a specific side of Quezon City for another). The system maps each batch to a rider based on geographic overlap between the batch's stop locations and the rider's coverage zone. The system presents a suggested assignment for the Admin to confirm or override.

When a rider is unavailable, the Admin assigns the batch to a reliever. If no reliever is available, the affected stops are rescheduled to the next day.

### 5.5 OR-Tools Route Optimization

Once a batch is assigned to a rider, OR-Tools solves a Capacitated Vehicle Routing Problem (CVRP) to determine the optimal stop sequence. The hub serves as the depot (start and end point of the route).

The solver sequences all stops in the batch (both pickups and deliveries) into a single optimized route that minimizes total travel distance or time. The solver does not distinguish between pickup and delivery stops for sequencing purposes. The stop type only determines the rider's required action at each location.

A conservative maximum stop count per route is configured as the capacity constraint. The Admin can adjust batch sizes if a rider reports overloading.

The rider receives the optimized route on the mobile app and may rearrange stops based on personal judgment. Riders know their areas and regular clients well enough to make informed decisions about stop order. The system's optimized sequence serves as a starting point, not a mandate.

### 5.6 Intra-Day Insertions

New bookings arriving after the daily cutoff may be presented to the member as a **same-day pickup request**. This is an exception flow, not the default booking promise. The standard pickup flow still starts at tomorrow.

The same-day request is shown only when the system detects at least one rider within 30 minutes of the pickup location. Even when shown, the request is not guaranteed. The nearby rider must manually approve the insertion.

- **Standard insertion:** The system notifies the nearby rider of the requested pickup stop. The rider may accept or decline.
- **Priority insertion:** The Admin flags the insertion as urgent. The rider's app shows an urgency indicator but the accept or decline decision still rests with the rider.

The system then simulates the insertion against the rider's active route. If the insertion would delay the remaining stops by more than 30 minutes, the request is rejected and the member must choose a pickup date of tomorrow or later.

If the rider declines, does not respond within the configured timeout, or no rider is within 30 minutes of the pickup location, the same-day request is not confirmed and the fallback is a pickup date of tomorrow or later.

---

## 6. Member Registration and Verification

### 6.1 Registration Flow

1. A new user downloads the Renier Express mobile app and submits a registration request.
2. The registration form collects: full name, contact number, email, and a declaration of DCPH membership.
3. The registration request enters a pending state and the Admin is notified.
4. The Admin (Mr. Alvarez) independently verifies the registrant against the DCPH membership community using personal community knowledge. No third-party API or automated verification is involved.
5. If verified, the Admin approves the account. The new Member receives a confirmation notification.
6. If the registrant cannot be verified, the Admin rejects the registration with an optional reason.

### 6.2 Trust Escalation for New Members

For first-time senders who are unknown to both the buyer and Mr. Alvarez, the team historically acts as a payment middleman: Renier Express collects payment from the buyer and pays the seller. Once the seller's identity and address have been confirmed through successful transactions, future buyers are advised to pay the seller directly.

The platform records member verification status but does not automate the middleman payment process. Payment handling remains outside the system's scope.

### 6.3 Address Management

Members can store multiple addresses in their profile. For new or unfamiliar recipients, the system prompts for an alternative delivery point (such as a workplace or a relative's address) as a fallback in case the primary address is inaccessible. Personal addresses are never exposed to other Members. Only the Admin and the assigned rider can view delivery addresses.

---

## 7. Rider Operations

### 7.1 Daily Workflow

1. The rider opens the app and views the assigned daily route.
2. The route displays an ordered list of stops. Each stop is labeled with its type (PICKUP or DELIVERY), the contact person's name, the address, and any relevant notes (time window preference, priority flag, special instructions).
3. The rider departs the hub with delivery parcels loaded.
4. The rider follows the optimized stop sequence, executing pickups and deliveries as encountered.
5. At pickup stops: the rider collects the parcel, verifies the item description, and confirms receipt on the app.
6. At delivery stops: the rider hands the parcel to the recipient and captures proof of delivery (photo, remarks, timestamp). The rider marks the shipment as paid or unpaid (for the shipping fee).
7. Picked-up parcels travel with the rider until the end of the day or until the rider makes a voluntary hub stop.
8. At the end of the day, the rider returns to the hub to drop off any collected pickups.

### 7.2 Route Flexibility

The optimized stop sequence is a suggestion. Riders can rearrange stops on the app based on their knowledge of the area, recipient availability, traffic conditions, or personal scheduling. The rider communicates directly with recipients when needed to confirm availability.

### 7.3 Voluntary Hub Stops

If the rider's route passes near the hub mid-day, the rider may choose to stop at the hub to drop off collected pickups. This is entirely at the rider's discretion. The system provides a "Hub Stop" button that the rider taps to log the visit. The system does not suggest, enforce, or optimize for mid-route hub visits.

### 7.4 Recipient Not Home

1. Before heading out, riders confirm deliveries with recipients via the app's messaging or notification features.
2. If there is no reply, the rider still proceeds to the address.
3. If the recipient is confirmed absent, the rider marks the stop as **Failed Attempt** with remarks.
4. The parcel stays with the rider and returns to the hub.
5. The order is automatically rescheduled. Rescheduled orders are flagged as priority deliveries for the next available date.

### 7.5 Weather and Operational Disruptions

Rain halts or limits operations because the diecast collectibles cannot get wet. On rainy days, only as many parcels as can fit in waterproof containers are dispatched. The Admin can adjust or cancel batches for the day. Motorcycle breakdowns are rare as vehicles are checked before each day's run.

### 7.6 Offline Functionality

The mobile app caches the assigned route list and delivery details locally using Hive (Flutter local storage). If the rider loses internet connectivity, they can still view their stop sequence and delivery details. However, status submission, address lookup, map rendering, and route updates require connectivity. Cached data syncs when the connection is restored.

---

## 8. Admin Operations

### 8.1 Daily Batch Review Workflow

1. The system generates DBSCAN batches from the day's stop pool (see Section 5.2).
2. The Admin opens the batch management screen and reviews the generated batches.
3. For each batch, the Admin sees: the list of stops (labeled PICKUP or DELIVERY), their locations on a map, and the suggested rider assignment.
4. The Admin may adjust batches: create, edit, split, merge, or move individual stops between batches.
5. The Admin confirms or overrides rider assignments.
6. Upon confirmation, OR-Tools generates the optimized route for each batch.
7. Riders are notified of their assignments.

### 8.2 Member Management

- Review and approve or reject pending member registrations
- View member profiles and order history
- Deactivate member accounts if necessary

### 8.3 Rider Management

- Assign and update rider coverage zones
- View rider status (active, unavailable)
- Assign relievers when a rider is unavailable
- Monitor rider delivery performance (completion rates, on-time rates)

### 8.4 Order Monitoring and Escalation

- View all active orders and their current statuses in real-time
- Receive persistent re-alerts for new bookings that have not been batched
- Receive alerts for rider declines on intra-day insertions
- Manually override order statuses when necessary (e.g., marking an order as Returned to Sender)
- Handle rescheduled and failed deliveries

### 8.5 Analytics Dashboard

The Admin dashboard displays:

- Daily, weekly, and monthly order volume
- Completion rates and failure rates
- Rider performance metrics
- Demand forecast charts (from Prophet, once model is active. Shows cold-start progress indicator before activation.) showing projected daily demand for the next 30 days with confidence intervals
- Historical demand pattern analysis: peak days, weekly rhythm, volume trends over time
- AI model status: current phase, accuracy metrics (Prophet MAPE, XGBoost MAE), last retrain date, manual retrain button

### 8.6 Daily Capacity Management

The Admin can adjust the daily capacity limit for any specific date. The default daily capacity limit is set in system configuration and applies to all dates. The Admin can override this default for individual dates based on operational judgment informed by Prophet forecast data, rider availability, weather conditions, or other factors.

When a Member submits a booking, the system checks confirmed order counts for the requested delivery date against the capacity limit for that date. If a date-specific override exists, it takes precedence over the default. Dates where confirmed orders meet or exceed the capacity limit are shown as unavailable on the Member's booking date picker.

---

## 9. Notification System

### 9.1 Notification Channels

| Channel | Recipients | Trigger |
|---------|-----------|---------|
| In-app notification | Admin, Member, Rider | Every status change relevant to the recipient's role |
| FCM push notification | Admin, Member, Rider | Same as in-app, delivered even when the app is not in the foreground |
| Text message shortcut (rider-initiated) | Non-member recipients | At key delivery milestones (Picked Up, Out for Delivery, Delivered, Failed Attempt). Opens native messaging app with pre-filled recipient number and status message. Rider sends manually. |

### 9.2 Role-Specific Notification Behavior

**Admin:**
- Notified of all new bookings, rider assignment confirmations, rider declines, failed deliveries, and rescheduled orders
- Persistent re-alerts for unacknowledged new bookings and rider declines (addresses the client's concern about missed messages)

**Member:**
- Notified of status changes on their own orders (Confirmed, Batched, Assigned, Picked Up, In Transit, Arrived at Hub, Out for Delivery, Delivered, Failed Attempt, Rescheduled, Returned to Sender, Cancelled)

**Rider:**
- Notified of new batch assignments, intra-day insertion requests, and order cancellations affecting their active route

**Rider (text message shortcut for non-member recipients):**
- At key delivery milestones (Picked Up, Out for Delivery, Delivered, Failed Attempt), the rider's stop detail screen shows a "Notify Recipient via Text" button
- Tapping the button opens the device's native messaging app (Android Messages, iOS Messages) with the recipient's phone number pre-filled in the "to" field and a status message pre-filled in the body field
- The pre-filled message follows a template: "Renier Express: Your delivery [reference_code] is now [status]. [Rider name], [contact number]."
- The rider reviews and sends the message manually. The system does not send any SMS automatically.
- This approach avoids the cost and complexity of an SMS gateway API while still providing recipient notification capability

### 9.3 Time Window Preferences

Members can specify a preferred time window (morning, afternoon, or evening) when submitting a booking. These preferences are soft constraints. They are displayed to the rider as metadata on the stop detail screen but are not enforced by the route optimizer. The rider uses the preference as guidance when deciding stop order.

---

## 10. Payment Acknowledgment

### 10.1 Scope

The platform manages logistics, not commerce. Payment processing, collection, and reconciliation are outside the system's scope. No payment gateway is integrated.

### 10.2 Proof of Delivery Payment Field

At the point of proof of delivery, the rider marks the shipment as **paid** or **unpaid**. This refers to the shipping fee, not the item price. The item itself is typically pre-paid by the buyer to the seller through a separate channel.

This payment acknowledgment field serves as a record for the Admin to track which shipping fees have been collected. It does not trigger any financial transaction within the system.

---

## 11. AI-Assisted Components

### 11.1 Demand Forecasting (Facebook Prophet)

Prophet is a time-series forecasting model trained on historical booking volume. It serves two admin-facing functions: forward-looking capacity planning and retrospective operational analytics.

**Integration points:**
- The Admin dashboard displays demand trend charts showing projected daily demand for the next 30 days with confidence intervals. The Admin uses these forecasts to make informed decisions about adjusting daily capacity limits, scheduling riders, and preparing hub resources.
- The Admin dashboard displays historical demand pattern analysis: peak days, weekly rhythm, volume trends over time. This helps the Admin understand operational patterns and plan accordingly.

**Booking date availability is not controlled by Prophet.** Date availability on the Member's booking form is determined by comparing confirmed order counts for a given date against the admin-adjustable daily capacity limit. The Admin can adjust the capacity limit for any specific date based on operational judgment informed by Prophet forecasts, rider availability, weather, or other factors.

**Cold-start behavior:** During the initial period when insufficient booking data exists (fewer days than the configured threshold, default 90 days), Prophet forecasts and historical pattern analysis are not available on the admin dashboard. The dashboard shows a data collection progress indicator. Booking date availability still functions normally using the default daily capacity limit vs confirmed order count.

**Training:** Triggered manually by the Admin via the AI dashboard. The model trains on aggregated daily booking counts from the `ai_training_data` table. The trained model is serialized and stored on the backend.

**Evaluation metric:** Mean Absolute Percentage Error (MAPE).

### 11.2 Delivery Time Estimation (XGBoost)

XGBoost is a gradient-boosted decision tree model trained on historical delivery data (distance, time of day, day of week, area, order volume, stop sequence position). It predicts the estimated delivery window for a specific order.

**Integration point:**
- Triggered when an order status changes to "Out for Delivery."
- The estimated delivery window is displayed on the Member's tracking screen.
- The response includes a `source` flag ("model" or "rule_based") so the UI can indicate forecast confidence.

**Cold-start behavior:** During the initial period when insufficient completed delivery data exists (fewer deliveries than the configured threshold, default 200 completed deliveries), the system returns a static estimated delivery window from system configuration. The tracking screen indicates when estimates are rule-based versus model-generated.

**Training:** Triggered manually by the Admin via the AI dashboard alongside Prophet. The model trains on delivery-level feature rows from `ai_training_data` where actual delivery duration has been recorded.

**Evaluation metrics:** Percentage of predictions within a 30-minute margin and Mean Absolute Error (MAE).

### 11.3 Cold-Start Handling

Both AI models require real operational data. Because no transaction records exist prior to deployment, and synthetic data training would reflect the proponents' assumptions rather than actual operational patterns, the system implements a cold-start fallback approach:

**Cold-Start Period:**
- AI components are fully implemented with training and inference pipelines.
- Until minimum data thresholds are met, Prophet forecasts and historical pattern analysis are not available on the admin dashboard. The dashboard displays a data collection progress indicator showing accumulation toward the training threshold.
- XGBoost falls back to a static estimated delivery window stored in system configuration. The tracking screen indicates when estimates are rule-based.
- Booking date availability is unaffected by the cold-start period. It always uses the deterministic check of confirmed order counts vs the admin-adjustable daily capacity limit.
- All API responses include a `source` field indicating whether the output is "rule_based" or "model" generated.

**Model Activation:**
- Once minimum data thresholds are met and the Admin triggers retraining, the models begin producing outputs.
- Prophet forecasts and historical pattern analysis appear on the admin dashboard.
- XGBoost predictions replace the static delivery time estimate on the member tracking screen.
- The Admin can view model accuracy metrics (Prophet MAPE, XGBoost MAE) on the AI dashboard.

**Ongoing Operation:**
- Retraining is performed manually on a weekly schedule via a backend endpoint triggered from the Admin AI dashboard. No automated retraining pipeline is included.
- The Admin can monitor model accuracy over time and retrain as needed.
- If model accuracy degrades, the Admin can review metrics and decide whether to retrain or adjust configuration parameters.

---

## 12. Algorithmic Components (Non-AI)

### 12.1 DBSCAN (Geographic Clustering)

DBSCAN is a classical density-based clustering algorithm. It is not machine learning. It operates deterministically on the day's stop coordinates and does not require training data or historical records. DBSCAN is functional from day one of deployment.

### 12.2 OR-Tools (Route Optimization)

Google OR-Tools is an open-source constraint programming and optimization library. The VRP solver is a deterministic algorithmic tool, not machine learning. It operates on the current day's batch assignments and does not require training data. OR-Tools is functional from day one of deployment.

---

## 13. System Boundaries and Exclusions

The following capabilities are explicitly outside the scope of the Renier Express platform:

| Exclusion | Rationale |
|-----------|-----------|
| Payment processing and reconciliation | The platform manages logistics, not commerce. A COD acknowledgment field at POD is sufficient. |
| Real-time rider GPS tracking | Continuous location transmission consumes battery and data on personal devices. Event-driven status updates provide sufficient visibility. |
| Hub inventory management | The platform tracks the delivery lifecycle but does not record physical parcel storage location or parcel count at hubs. Mr. Alvarez manages staging through his own system. |
| Insurance, claims, and liability tracking | Out of scope for this capstone. |
| Non-member booking | All users must be registered DCPH members per the client's directive. Non-member recipients receive status updates through a rider-initiated text message shortcut, not through the platform directly. |
| Automated member verification | Verification relies on Mr. Alvarez's personal community knowledge. No third-party DCPH membership API exists. |
| SMS gateway integration | Recipient notifications are handled through a text message shortcut on the rider's device that opens the native messaging app with pre-filled content. No automated SMS API (Semaphore or otherwise) is integrated. |
| Automated retraining pipeline | Model retraining is manual and weekly. |
| Multi-operator generalization | The system is designed specifically for Renier Express and is not intended for adaptation to other operators. |

---

## 14. Glossary

| Term | Definition |
|------|-----------|
| Order | The confirmed, actionable unit that flows through the system. Represents a single parcel moving from one sender to one recipient. |
| Booking | The act of submitting a delivery request through the platform. Once confirmed, a booking becomes an order. |
| Stop | A single location that a rider must visit on a given day. Each stop is either a PICKUP (collect parcel from sender) or a DELIVERY (hand parcel to recipient). |
| Batch | A geographic cluster of stops generated by DBSCAN for a specific day. A batch is assigned to a single rider. |
| Hub | A physical sorting and staging location (Bulacan or Makati) where parcels are stored between pickup and delivery. |
| Depot | The hub assigned to a rider's batch, serving as the start and end point of the optimized route in the VRP solver. |
| Coverage Zone | A pre-assigned geographic area that determines which batches a rider is eligible to receive. |
| POD (Proof of Delivery) | A photo, remarks, and timestamp captured by the rider at the point of delivery to confirm successful handoff. |
| Noise Point | A stop that DBSCAN cannot assign to any geographic cluster. Noise points are flagged for manual Admin assignment. |
| Intra-Day Insertion | A same-day pickup request that may be added to a rider's active route after the daily cutoff. It is shown only when a rider is within 30 minutes of the pickup location, requires manual rider approval, and falls back to a pickup date of tomorrow or later if not confirmed. |
| Cold Start | The initial period after deployment when the AI models lack sufficient training data. Addressed through the three-phase deployment approach. |
| DCPH | Diecast Car Collectors of the Philippines. The community group whose members constitute the platform's user base. |

---

## Revision History

| Version | Date | Changes |
|---------|------|---------|
| 1.0 | April 2026 | Initial draft based on client interview, presentation script, and system design discussions |
