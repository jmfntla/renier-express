
## How Your E2E Workflow Works

Maestro finds UI elements through Flutter's **accessibility tree**. Your project uses a dual-key pattern: every interactive widget gets both a Flutter `key` and a `Semantics(identifier:)` wrapper via `TestKeys.semantics()`. Maestro's `id:` selector matches against the semantic identifier.

The central registry is [test_keys.dart](mobile/lib/config/test_keys.dart) — all IDs live here, referenced by both Dart screens and Maestro YAML flows.

---

## Guidelines for New Screens

### 1. Naming Convention for Test IDs

Follow the existing dot-notation pattern: **`feature.component`** or **`feature.action.qualifier`**

| Pattern | Example | When to use |
|---|---|---|
| `screen.field` | `checkout.address` | Static input fields |
| `screen.action` | `checkout.submit` | Buttons, tappable actions |
| `screen.section.detail` | `checkout.summary.total` | Nested/grouped elements |
| `screen.action.${id}` | `admin.orders.cancel.$orderId` | Dynamic list items (use a factory method) |

### 2. Register Keys in `test_keys.dart`

**Static keys** — one `const` per interactive element:
```dart
static const checkoutAddress = ValueKey('checkout.address');
static const checkoutSubmit = ValueKey('checkout.submit');
```

**Dynamic keys** — factory method for list items with IDs:
```dart
static ValueKey<String> checkoutItem(String itemId) =>
    ValueKey('checkout.item.$itemId');
```

### 3. Wrap Every Interactive Widget

Apply the dual-key pattern — `TestKeys.semantics()` wrapper + `key:` on the widget:

```dart
TestKeys.semantics(
  TestKeys.checkoutSubmit,
  ElevatedButton(
    key: TestKeys.checkoutSubmit,
    onPressed: _submit,
    child: const Text('Place Order'),
  ),
),
```

Both are needed: the `Semantics` wrapper gives Maestro its `id:` target, and the `key:` gives Flutter its widget identity.

### 4. What Needs a Test ID (and What Doesn't)

**Must have test IDs:**
- All tappable elements (buttons, links, chips, list items)
- All input fields (text fields, dropdowns, checkboxes, toggles)
- Elements you'll assert visibility on (headers, status indicators, empty states)
- Navigation items (use `TestKeys.navItem(label)`)
- Confirmation dialogs — use `dialog.confirm` / `dialog.cancel`

**Skip test IDs for:**
- Decorative elements (dividers, icons, spacers)
- Static labels that aren't assertion targets
- Layout wrappers (Column, Padding, etc.)

### 5. Design for Maestro Scrollability

If your screen scrolls, ensure Maestro can reach off-screen elements:
- Wrap content in `SingleChildScrollView` or `ListView`
- Maestro uses `scrollUntilVisible` — elements must be in a scrollable ancestor
- Don't nest scrollables without clear boundaries (Maestro can only scroll one at a time)

### 6. Naming Rules Checklist

- **Lowercase, dot-separated**: `feature.component` — never camelCase or dashes
- **Feature prefix matches the screen's role**: `member.`, `rider.`, `admin.`, `booking.`, `pod.`
- **Use underscores within segments**: `book_delivery`, `mark_all_read`
- **Dynamic IDs interpolate the entity ID last**: `admin.members.approve.$memberId`
- **Reusable modals get their own prefix**: `dialog.confirm`, `address.search`

### 7. Corresponding Flow YAML

After building the screen, write a flow file that references the same IDs:

```yaml
appId: com.renierexpress.renier_express
---
- runFlow:
    file: _helpers/login.yaml
    env:
      EMAIL: ${CHECKOUT_USER_EMAIL}
      PASSWORD: ${CHECKOUT_USER_PASSWORD}
- tapOn:
    id: "checkout.address"
- inputText: "123 Main St"
- hideKeyboard
- scrollUntilVisible:
    element:
      id: "checkout.submit"
    direction: DOWN
- tapOn:
    id: "checkout.submit"
- assertVisible:
    id: "checkout.confirmation"
```

### 8. Quick Reference — The Pattern at a Glance

```
test_keys.dart  →  defines the ID as ValueKey<String>
screen.dart     →  wraps widget with TestKeys.semantics(key, widget)
flow.yaml       →  references the same string via id: "..."
run-e2e.ps1     →  passes dynamic values (member IDs, etc.) as env vars
db-assert.ts    →  verifies backend state between flows
```

Every new screen just plugs into this chain. Define keys, wrap widgets, write the flow.