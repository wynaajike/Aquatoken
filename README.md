# AquaToken Smart Contract

**Water Access Payment System**

## Overview

AquaToken is a blockchain-based water access system using prepaid credits for community wells, purification systems, and water distribution. It addresses **UN SDG 6: Clean Water and Sanitation** by ensuring equitable access to clean water.

## Features

* **User Management**: Register users with household size and access levels (Basic, Premium, Emergency).
* **Credits System**: Purchase water credits using STX. 1 credit = 10 liters.
* **Dispensing Water**: Deducts credits, tracks daily usage, and enforces limits.
* **Stations**: Register, refill, and manage water stations with source type, quality, and status.
* **Quality Testing**: Record water quality tests, update safety and station status.
* **Transactions**: Every dispensing or purchase generates a verifiable transaction record.
* **Community Funds**: Manage contributions and allocations for community-based water funds.
* **Statistics**: Track platform usage, total users, stations, liters dispensed, and revenue.
* **Admin Functions**: Update exchange rate, activate stations, enforce quality standards.

## Data Structures

* **water-stations**: Registry of water distribution points.
* **water-users**: User details, balances, allowances, and usage.
* **water-transactions**: Records of credit purchases and water dispensing.
* **station-operators**: Station managers with revenue, service ratings, and managed stations.
* **quality-tests**: Records of water safety checks.
* **maintenance-records**: Logs of station maintenance activities.
* **community-funds**: Funds for specific communities and projects.

## Constants

* **Liters per credit**: 10
* **Daily basic allowance**: 50 liters
* **Access levels**: Basic, Premium, Emergency
* **Station statuses**: Active, Maintenance, Offline, Empty
* **Water quality levels**: Potable, Treated, Raw, Contaminated

## Key Functions

### User Management

* `register-user(user-name, location, household-size, access-level)`
* `purchase-credits(credits-amount)`

### Water Dispensing

* `dispense-water(station-id, liters-requested)`

### Station Management

* `register-station(station-name, location, source-type, capacity, credits-per-liter, community)`
* `refill-station(station-id, liters-added)`

### Quality Testing

* `conduct-quality-test(station-id, ph-level, tds-level, bacteria-count, chlorine-level, test-method)`

### Read-Only Queries

* `get-user-info(user)`
* `get-station-info(station-id)`
* `get-transaction-info(transaction-id)`
* `calculate-cost(station-id, liters, user)`
* `check-daily-allowance(user)`
* `get-platform-stats()`

### Admin Functions

* `update-exchange-rate(new-rate)`
* `activate-station(station-id)`

## Error Codes

* `u800`: Not authorized
* `u801`: Invalid amount
* `u802`: Insufficient credits
* `u803`: Station not found
* `u804`: User not found
* `u805`: Station inactive
* `u806`: Invalid quality
* `u807`: Maintenance required
* `u808`: Daily limit exceeded
* `u809`: Invalid operator
* `u810`: Insufficient balance

## Use Cases

* Prepaid water access in rural/urban communities.
* Monitoring and managing water station performance.
* Enforcing safe water distribution through quality tests.
* Supporting subsidies and emergency water allocation.
* Building community trust with transparent records.

---

**AquaToken – Empowering communities with fair and transparent water access.**
