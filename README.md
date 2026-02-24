# NutrientProof

A Stacks smart contract that tokenizes fertilizer composition data as SIP-009 NFTs, with oracle-fed on-chain verification of application compliance and environmental impact tracking.

---

## Overview

NutrientProof enables fertilizer producers to register batch composition data on-chain, mint NFTs representing verified batches, and receive oracle-submitted compliance reports covering nutrient runoff, heavy metal thresholds, and soil health metrics. Applicators log field-level application events, and a per-field environmental impact ledger accumulates data over time. External integrators can validate batches against custom regulatory thresholds.

---

## Features

- **Batch registration** - Producers record full nutrient composition and contaminant levels for each fertilizer lot, including an IPFS content identifier for off-chain documents.
- **Compliance scoring** - A deterministic on-chain algorithm scores each batch from 0 to 10,000 basis points across nitrate levels, heavy metals (lead, cadmium, arsenic), and organic content ratio.
- **NFT minting (SIP-009)** - Compliant, non-expired batches can be tokenized. Each token maps bidirectionally to its source batch.
- **Oracle registry** - The contract owner registers and manages trusted oracles that submit field-level compliance reports.
- **Application logging** - Applicators record fertilizer application events (rate and area) against a specific batch and field.
- **Environmental compliance reports** - Active oracles submit reports containing runoff measurements, soil pH, and an environmental score. Reports automatically update the associated application record status.
- **Field impact ledger** - Cumulative per-field tracking of nitrogen and phosphorus applied, average runoff score, and application count.
- **Report challenges** - The contract owner or batch producer can flag a report and mark the associated application as disputed.
- **Custom threshold validation** - Read-only function allows external callers to validate a batch against their own regulatory limits.
- **Protocol pause** - The contract owner can halt all state-changing operations.

---

## Compliance Thresholds

All values are stored as integers scaled by 100 (two decimal places).

| Parameter | Limit | Stored Value |
|---|---|---|
| Nitrate (ppm) | 50.00 max | `u5000` |
| Phosphorus (ppm) | 25.00 max | `u2500` |
| Heavy metals - lead, cadmium, arsenic (ppm) | 1.00 max each | `u100` |
| Organic content ratio | 20.00% min | `u2000` |
| Report validity | ~10 days | `u1440` blocks |

---

## Contract Functions

### Admin

#### `set-paused`
```
(set-paused (paused bool))
```
Pauses or unpauses the protocol. Only the contract owner can call this. When paused, all public state-changing functions revert.

---

#### `register-oracle`
```
(register-oracle (oracle principal) (name (string-ascii 64)))
```
Registers a new trusted oracle. The oracle is immediately set to active. Fails if the principal is already registered.

---

#### `deactivate-oracle`
```
(deactivate-oracle (oracle principal))
```
Marks a registered oracle as inactive. The oracle can no longer submit compliance reports.

---

#### `reactivate-oracle`
```
(reactivate-oracle (oracle principal))
```
Restores an inactive oracle to active status.

---

### Producer

#### `register-batch`
```
(register-batch
  (product-name   (string-ascii 128))
  (lot-number     (string-ascii 32))
  (nitrogen-pct   uint)
  (phosphorus-pct uint)
  (potassium-pct  uint)
  (sulfur-pct     uint)
  (calcium-pct    uint)
  (magnesium-pct  uint)
  (nitrate-ppm    uint)
  (lead-ppm       uint)
  (cadmium-ppm    uint)
  (arsenic-ppm    uint)
  (organic-ratio  uint)
  (expiry-blocks  uint)
  (ipfs-cid       (string-ascii 64)))
```
Registers a new fertilizer batch under the caller's principal. Computes and stores a compliance score. All percentage values are scaled by 100 (e.g., 45% nitrogen is `u4500`). Contaminant values are ppm scaled by 100. Returns the new `batch-id`.

---

#### `mint-token`
```
(mint-token (batch-id uint) (token-uri-str (string-ascii 256)))
```
Mints a SIP-009 NFT for a batch owned by the caller. The batch must pass all hard-limit compliance checks and must not be expired. Each batch can only be tokenized once. Returns the new `token-id`.

---

### Applicator

#### `log-application`
```
(log-application
  (batch-id   uint)
  (field-id   (string-ascii 32))
  (rate-kg-ha uint)
  (area-ha    uint))
```
Records a fertilizer application event for a specific batch and field. The batch must be verified (tokenized) and not expired. Application rate and area must be greater than zero. The record is created with status `"pending"`.

---

### Oracle

#### `submit-compliance-report`
```
(submit-compliance-report
  (batch-id            uint)
  (field-id            (string-ascii 32))
  (application-rate    uint)
  (nitrate-runoff      uint)
  (phosphorus-runoff   uint)
  (soil-ph             uint)
  (environmental-score uint)
  (compliant           bool)
  (notes               (string-ascii 256)))
```
Submits an environmental compliance report for a field application. Caller must be a registered, active oracle. `soil-ph` must be between `u300` (3.00) and `u1100` (11.00). `environmental-score` must be 0-10000. Updates the linked application record to `"verified"` or `"flagged"`, increments the oracle's report counter, and updates the field impact ledger. Returns the new `report-id`.

---

### Owner / Producer

#### `challenge-report`
```
(challenge-report (report-id uint) (reason (string-ascii 256)))
```
Flags a compliance report as disputed. Only the contract owner or the batch producer may call this. Sets the associated application record status to `"flagged"`.

---

### Token Owner

#### `transfer`
```
(transfer (token-id uint) (sender principal) (recipient principal))
```
SIP-009 compliant transfer. The transaction sender must match `sender` and must own the token.

---

#### `update-token-uri`
```
(update-token-uri (token-id uint) (new-uri (string-ascii 256)))
```
Updates the metadata URI for a token. Caller must be the current token owner.

---

#### `burn-token`
```
(burn-token (token-id uint))
```
Permanently destroys a token. Caller must be the current token owner.

---

### Read-Only

| Function | Parameters | Returns |
|---|---|---|
| `get-last-token-id` | none | `(ok uint)` |
| `get-token-owner` | `token-id uint` | `(ok (optional principal))` |
| `get-token-uri` | `token-id uint` | URI map entry |
| `get-batch` | `batch-id uint` | Batch map entry |
| `get-token-batch` | `token-id uint` | Token-to-batch mapping |
| `get-batch-token` | `batch-id uint` | Batch-to-token mapping |
| `get-report` | `report-id uint` | Compliance report entry |
| `get-oracle` | `oracle principal` | Oracle registry entry |
| `is-oracle-active` | `oracle principal` | `bool` |
| `get-batch-report-count` | `batch-id uint` | `uint` |
| `get-batch-report-at` | `batch-id uint`, `index uint` | Report index entry |
| `get-application-record` | `batch-id uint`, `field-id string` | Application record entry |
| `get-field-impact` | `field-id (string-ascii 32)` | Field impact ledger entry |
| `is-paused` | none | `bool` |
| `get-batch-summary` | `batch-id uint` | Batch, token, report count, compliance status, expiry status |
| `validate-batch-custom` | `batch-id uint`, `max-nitrate uint`, `max-heavy-metal uint`, `min-organic uint` | Per-parameter pass/fail and compliance score |

---

## Error Codes

| Code | Constant | Description |
|---|---|---|
| `u100` | `ERR-NOT-OWNER` | Caller is not the contract owner |
| `u101` | `ERR-NOT-AUTHORIZED` | Caller is not authorized or protocol is paused |
| `u102` | `ERR-TOKEN-NOT-FOUND` | Token does not exist |
| `u103` | `ERR-ALREADY-EXISTS` | Resource already registered |
| `u104` | `ERR-INVALID-PARAM` | A parameter value is out of range |
| `u105` | `ERR-ORACLE-NOT-REGISTERED` | Oracle is not registered or is inactive |
| `u106` | `ERR-COMPLIANCE-FAILED` | Batch fails compliance thresholds |
| `u107` | `ERR-TRANSFER-FAILED` | NFT transfer failed |
| `u108` | `ERR-NOT-TOKEN-OWNER` | Caller does not own the token |
| `u109` | `ERR-REPORT-NOT-FOUND` | Report ID does not exist |
| `u110` | `ERR-BATCH-NOT-FOUND` | Batch ID does not exist |
| `u111` | `ERR-ALREADY-VERIFIED` | Batch has already been tokenized |
| `u112` | `ERR-EXPIRED` | Batch has passed its expiry block |

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2 or later
- [Node.js](https://nodejs.org/) v18 or later (for Vitest-based tests)
- [Stacks CLI](https://docs.hiro.so/stacks-cli) (for mainnet/testnet deployment)

### Setup

1. Clone the repository:

```bash
git clone https://github.com/your-org/nutrient-proof.git
cd nutrient-proof
```

2. Install Clarinet dependencies and verify the contract:

```bash
clarinet check
```

3. Install Node.js dependencies (if using the test suite):

```bash
npm install
```

---

## Running Tests

```bash
clarinet test
```

To run a specific test file:

```bash
clarinet test tests/nutrient-proof_test.ts
```

---

## Deployment

### Local Devnet

Start a local Stacks devnet and deploy the contract:

```bash
clarinet devnet start
```

Clarinet will deploy all contracts defined in `Clarinet.toml` to the local devnet automatically.

### Testnet

1. Configure your deployer account in `settings/Testnet.toml` with a funded testnet STX address.

2. Deploy using the Stacks CLI:

```bash
stacks-cli deploy \
  --contract-name nutrient-proof \
  --contract-file contracts/nutrient-proof.clar \
  --network testnet \
  --fee 2000
```

3. Confirm deployment by querying the contract on the [Hiro Testnet Explorer](https://explorer.hiro.so/?chain=testnet).

### Mainnet

1. Configure your deployer account in `settings/Mainnet.toml`.

2. Ensure the deployer wallet holds sufficient STX to cover the deployment fee.

3. Deploy:

```bash
stacks-cli deploy \
  --contract-name nutrient-proof \
  --contract-file contracts/nutrient-proof.clar \
  --network mainnet \
  --fee 5000
```

4. After deployment, register your first trusted oracle by calling `register-oracle` from the deployer address.

---

## Usage Workflow

1. **Contract owner** deploys the contract and registers one or more trusted oracle principals via `register-oracle`.
2. **Producer** calls `register-batch` with full composition data and an IPFS CID pointing to the lab report.
3. **Producer** calls `mint-token` for any batch that passes compliance thresholds, minting a SIP-009 NFT.
4. **Applicator** calls `log-application` to record a field-level fertilizer application event.
5. **Oracle** calls `submit-compliance-report` after measuring field conditions. The application record is updated to `"verified"` or `"flagged"` and the field impact ledger is updated.
6. **Producer or owner** may call `challenge-report` to dispute an oracle finding.
7. **Integrators** call `validate-batch-custom` with jurisdiction-specific limits to run independent compliance checks.

---

## License

MIT