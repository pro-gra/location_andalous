# WhatsApp booking alerts

The backend sends one WhatsApp Cloud API template message whenever a new booking document is created.

## Required Meta setup

1. Create or select a Meta app with the WhatsApp product enabled.
2. Connect the agency's WhatsApp Business phone number.
3. In WhatsApp Manager, create and get approval for a French utility template named `new_booking_request`.
4. The template body must contain exactly four text placeholders in this order:
   - Customer name
   - Vehicle model
   - Rental dates
   - Booking tracking code
5. Copy the permanent access token and the WhatsApp Phone Number ID from the WhatsApp API setup.

If you use a different approved template name, store that exact name in the final secret below. Keep the four body parameters in the same order.

## Configure Firebase secrets

Run these commands from the project folder. Firebase CLI will prompt for each value; do not paste secrets into source code or commit them.

```powershell
firebase functions:secrets:set WHATSAPP_ACCESS_TOKEN --project <FIREBASE_PROJECT_ID>
firebase functions:secrets:set WHATSAPP_PHONE_NUMBER_ID --project <FIREBASE_PROJECT_ID>
firebase functions:secrets:set WHATSAPP_OWNER_NUMBER --project <FIREBASE_PROJECT_ID>
firebase functions:secrets:set WHATSAPP_TEMPLATE_NAME --project <FIREBASE_PROJECT_ID>
```

- `WHATSAPP_ACCESS_TOKEN`: Meta permanent/system-user token.
- `WHATSAPP_PHONE_NUMBER_ID`: numeric Phone Number ID from Meta, not the visible phone number.
- `WHATSAPP_OWNER_NUMBER`: owner's WhatsApp number in international format, digits only (example format: 2126XXXXXXXX).
- `WHATSAPP_TEMPLATE_NAME`: approved template name, normally `new_booking_request`.

Then deploy the functions:

```powershell
firebase deploy --only functions --project <FIREBASE_PROJECT_ID>
```

The notification function is named `notifyOwnerOfNewBooking`. Check its Cloud Functions logs after sending a test booking. A missing secret or Meta template rejection is logged as a delivery failure.

## Important

WhatsApp template messages must use a template approved by Meta. This feature does not send an ordinary free-form message. The owner number must be a WhatsApp recipient permitted by the Meta WhatsApp Business account.
