# Icon rule (owner's choice, 2026-11-04)

Flutter's built-in Material Icons in their **rounded** variants -- the style
of the "4th render" the owner picked after comparing Lucide, Phosphor,
Material Symbols and Material on a real screen. An outlined-everywhere pass
and a Lucide pass were both tried and rejected.

- Glyphs: what the app used before Lucide (commit 203b744), so e.g.
  `insights`, `person_add_alt_1`, `list_alt`, `notifications_none`, `tune`,
  `grid_view` -- each as `_rounded`.
- Exceptions, exactly as the render showed them: `inventory_2_outlined`,
  `home_outlined`, `delivery_dining_outlined` (Available Riders), and Pending
  Bookings uses the render's `bar_chart_rounded`.
- Brand logo: not an icon. It is the pin image, `BrandPin` in
  `lib/widgets/app_ui.dart`. `electric_moped_rounded` stays only where it means
  "rider" or "batch".
- A glyph with no `_rounded` variant keeps its plain name.

To check: `grep -rhoE 'Icons\.[a-z_0-9]+' lib | grep -vE '_rounded$'` should
list only the three `_outlined` exceptions.
