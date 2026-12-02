# The Style Collective

**GitHub Pages URL (after the first deployment):** [The Style Collective](https://prernaingale501-bit.github.io/the-style-collective/)

GitHub Pages deploys from the `main` branch through GitHub Actions. To activate the first
deployment, open **Settings → Pages** in the repository and set **Build and deployment → Source**
to **GitHub Actions**. Later pushes to `main` deploy automatically.

Build a complete, production-ready, premium multi-vendor fashion e-commerce marketplace.

PROJECT TYPE:
Multi-vendor fashion marketplace for men, women, kids, footwear, accessories, beauty, and lifestyle products.

DESIGN INSPIRATION:
Create a visually stunning, premium fashion shopping experience inspired by Myntra, AJIO, Zara, H&M, and Nykaa Fashion.

TECHNOLOGY:
- Frontend: React + TypeScript
- Styling: Tailwind CSS
- UI Components: shadcn/ui
- Icons: Lucide React
- Backend: Supabase
- Database: Supabase PostgreSQL
- Authentication: Supabase Auth
- Storage: Supabase Storage
- Server-side logic: Supabase Edge Functions

IMPORTANT:
Build functional features, not just static UI designs. All buttons, forms, filters, dashboards, and navigation must work.

DESIGN SYSTEM:
- Premium, elegant, modern fashion aesthetic.
- White and warm ivory backgrounds.
- Black typography with subtle beige accents.
- Use elegant typography such as Playfair Display for selected headings and Inter for body text.
- Large fashion photography and editorial banners.
- Smooth hover animations and micro-interactions.
- Rounded product cards with subtle shadows.
- Beautiful product grids.
- Responsive layouts for desktop, tablet, and mobile.
- Sticky navigation and premium mega menus.
- Clean spacing and excellent visual hierarchy.

CUSTOMER FEATURES:

1. Homepage:
- Premium hero banner with fashion campaign imagery.
- Men, Women, Kids, Accessories and Footwear categories.
- Trending products.
- New arrivals.
- Best sellers.
- Trending brands.
- Shop by occasion.
- Seasonal collections.
- Discount offers.
- Recommended products.
- Recently viewed products.
- Newsletter subscription.
- Instagram-style fashion gallery.

2. Authentication:
- Customer registration.
- Login and logout.
- Email verification.
- Forgot password.
- Google login.
- Customer profile management.

3. Product Listing:
- Product categories and subcategories.
- Brand filters.
- Price range filter.
- Size filters.
- Color filters.
- Discount filters.
- Ratings filter.
- Sorting by popularity, newest, price and rating.
- Grid and list views.
- Pagination or load more.

4. Product Details:
- Multiple product images.
- Image zoom.
- Product videos.
- Product title and brand.
- Price and discount.
- Available sizes and colors.
- Size guide.
- Stock availability.
- Product description.
- Material and care instructions.
- Product ratings and reviews.
- Customer questions and answers.
- Similar products.
- Wishlist.
- Add to cart.
- Buy now.

5. Shopping Cart:
- Add and remove products.
- Update quantities.
- Change sizes and colors.
- Apply coupons.
- Calculate subtotal, discounts, shipping and total.
- Cart persistence.

6. Checkout:
- Customer address management.
- Add new delivery address.
- Shipping method.
- Coupon application.
- Order summary.
- Payment integration.
- Order confirmation.

7. Payment:
- Razorpay integration for Indian payments.
- UPI, cards, net banking and supported wallets.
- Cash on Delivery.
- Payment verification through secure backend functions.
- Refund management.

8. Customer Dashboard:
- Profile management.
- My orders.
- Order tracking.
- Wishlist.
- Saved addresses.
- Returns and refunds.
- Cancel orders.
- Reviews and ratings.
- Notifications.

9. Additional Features:
- Global product search.
- Search suggestions.
- Recently viewed products.
- Compare products.
- Gift cards.
- Loyalty points.
- Referral system.
- Promotional banners.
- Customer support and FAQ.
- WhatsApp support integration.

MULTI-VENDOR FEATURES:

Create a complete vendor registration and management system.

Vendor registration form must include:
- Owner full name.
- Business name.
- Email.
- Phone number.
- Business address.
- GST number.
- PAN number.
- Bank account details.
- Business type.
- Store logo.
- Business documents.
- Terms and conditions acceptance.

Vendor approval workflow:
- New vendors must have PENDING status.
- Vendors cannot sell products until approved by admin.
- Admin can approve, reject or request additional documents.
- Vendor receives approval notifications.
- Approved vendors can access their dashboard.

Vendor dashboard:
- Sales overview.
- Total revenue.
- Total orders.
- Pending orders.
- Completed orders.
- Product management.
- Add/edit/delete products.
- Product images and galleries.
- Product sizes and colors.
- Product inventory.
- SKU management.
- Bulk product upload.
- Order management.
- Shipping management.
- Return requests.
- Customer reviews.
- Commission details.
- Earnings and payout history.
- Sales reports.
- Store profile management.

ADMIN DASHBOARD:

Create a powerful admin dashboard with:
- Total revenue.
- Total customers.
- Total vendors.
- Total products.
- Total orders.
- Pending vendor applications.
- Pending product approvals.
- Sales analytics.
- Revenue charts.
- Order statistics.
- Vendor management.
- Customer management.
- Product management.
- Category management.
- Brand management.
- Coupon management.
- Banner management.
- Commission management.
- Payment management.
- Refund management.
- Payout management.
- Review moderation.
- Reports and analytics.
- Website settings.

ADMIN PERMISSIONS:
- Approve or reject vendors.
- Suspend or activate vendors.
- Approve or reject vendor products.
- Manage all orders.
- Manage customers.
- Set vendor commission percentages.
- Manage categories and brands.
- Create promotional campaigns.
- Manage homepage banners.
- View all transactions.
- Manage refunds and payouts.
- Control website settings.

DATABASE:
Create properly structured relational database tables for:
- profiles
- roles
- vendors
- vendor_documents
- categories
- brands
- products
- product_images
- product_variants
- inventory
- carts
- cart_items
- wishlists
- addresses
- orders
- order_items
- payments
- coupons
- reviews
- returns
- refunds
- vendor_commissions
- vendor_payouts
- notifications
- banners

SECURITY:
- Implement role-based access control.
- Use Supabase Row Level Security.
- Customers can only access their own private data.
- Vendors can only manage their own products and orders.
- Admins have authorized management access.
- Protect payment and vendor financial information.
- Validate all data on the backend.
- Never expose secret API keys in frontend code.

FINAL REQUIREMENT:
Build a complete, premium, responsive multi-vendor fashion marketplace with fully connected frontend, backend, authentication, database, storage and admin management.

Do not use placeholder functionality for important features. Implement real database operations and clear loading, success and error states.

This project was built with [Lovable](https://lovable.dev).

## Build with Lovable

Continue developing this project in the [Lovable editor](https://lovable.dev/projects/077bb881-7300-4e70-a5e7-1a395eabf486).

- **Ship faster**: describe what you want to build and Lovable handles the code.
- **Stay in sync**: every change made in Lovable is committed straight to this repository.
- **Full ownership**: this code is yours. Push to `main` on GitHub and your changes sync back into Lovable, ready for your next prompt.

## Development

Prefer working locally? You need Node.js and npm — [install with nvm](https://github.com/nvm-sh/nvm#installing-and-updating).

```sh
git clone <this-repository-url>
cd <repository-name>
npm i
npm run dev
```
