# FieldReach Connect

Act as a Principal Software Architect. I am building a full-stack Field CRM & Expense Tracker for a medical distribution agency using a PostgreSQL/Supabase backend. 



To conserve my credits and maximize efficiency, do not generate any code or UI yet. First, enter Plan Mode, map out the relational database schema, and wait for my approval.



Please structure the backend with these four tightly linked tables to support maximum capacity and prevent any duplicate hospital entries:



1. h_master (Hospital Locations)

   - id (UUID, Primary Key)

   - h_name (Text, Required)

   - branch_area (Text, Required - e.g., Goripalayam, Anna Nagar)

   - city (Text, Required - e.g., Madurai)

   - Constraint: Create a UNIQUE composite index on (h_name, branch_area, city) to explicitly block duplicate branch profiles.



2. h_contacts (Personnel Directory)

   - id (UUID, Primary Key)

   - h_id (UUID, Foreign Key linking to h_master, cascade delete)

   - contact_name (Text, Required)

   - posting_designation (Text, Required - e.g., Chief Doctor, Assistant Doctor, Chief Technician, Personal Secretary, Purchase Manager)

   - phone_number (Text)



3. staff_profiles (App Access)

   - id (UUID, Primary Key linked to Supabase Auth)

   - staff_name (Text, Required)

   - role (Text, Default: 'worker', Choices: ['admin', 'worker'])



4. daily_visit_logs (Activity & Expense Records)

   - id (UUID, Primary Key)

   - date (Date, Required, Default: now)

   - staff_id (UUID, Foreign Key linking to staff_profiles)

   - h_id (UUID, Foreign Key linking to h_master)

   - contact_met_id (UUID, Foreign Key linking to h_contacts)

   - purpose (Text, Choices: ['Product Demo', 'New Order Taking', 'Payment Collection', 'Relationship Building'])

   - outcome_notes (Text, Required)

   - travel_expense (Numeric, Default: 0)

   - food_expense (Numeric, Default: 0)

   - lodge_expense (Numeric, Default: 0)

   - expense_remarks (Text)



Once you have generated this exact entity relationship plan, display the schema clearly and ask for my 

confirmation to begin building the UI.

This project was built with [Lovable](https://lovable.dev).

## Build with Lovable

Continue developing this project in the [Lovable editor](https://lovable.dev/projects/b1203eb2-1c9f-47cd-9d54-8633f8a1f4ba).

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
