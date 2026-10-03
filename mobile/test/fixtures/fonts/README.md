Fonts used only by form layout tests (not bundled into the app):

- BeVietnamPro-Regular.ttf: https://github.com/google/fonts/tree/main/ofl/bevietnampro
- PlusJakartaSans.ttf (variable weight): https://github.com/google/fonts/tree/main/ofl/plusjakartasans

Both use the SIL Open Font License; the license files are included here.
The asset mock supplies regular Be Vietnam Pro for other weights because the
paint assertions measure regular helper/error text. Plus Jakarta Sans uses its
variable font. Keeping local fixtures avoids network requests and Ahem metrics.
