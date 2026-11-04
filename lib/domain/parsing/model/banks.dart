// The bank registry (AD-9): the only list of supported Indian banks. Adding
// or verifying a bank is a data change here, never new code.
//
// Source: RBI, "List of Scheduled Commercial Banks (SCBs)", the PDF linked
// from https://rbi.org.in/scripts/bs_viewcontent.aspx?Id=3657
// (https://rbidocs.rbi.org.in/rdocs/Content/PDFs/LSCBSC925ABF8A7E04824BA04596DF5C44006.PDF).
// The PDF prints no date; its embedded metadata date is 2026-10-13.
// Names are copied as the PDF spells them, in its order.
//
// Per sector: 12 SBI and nationalised (publicSector), 21 domestic private
// (privateSector), 11 small finance, 4 payments, 44 foreign. The PDF's 28
// regional rural banks are excluded; the generic patterns cover them.
//
// Additions from RBI "Banks in India"
// (https://rbi.org.in/commonman/English/Scripts/BanksInIndia.aspx):
// Jio Payments Bank Limited (payments, after the RBI payments banks), and the
// two local area banks, Coastal Local Area Bank Ltd. and Krishna Bhima
// Samruddhi Local Area Bank Limited (localArea). Payments total 5.
//
// Sender-key sources: each key is the normalized DLT header core
// (normalizeSender(key) == key) and carries a trailing comment with its tier
// and source(s).
// - Tier A: the bank's own page naming the header; one is enough.
// - Tier B: two independent non-bank sources agreeing on which bank owns the
//   header (a header directory, real parser test samples, news quoting the
//   bank).
// - Anything weaker gives no key, and a bank with no qualifying source has
//   no keys. A header owned by a different legal entity (SBI Card's SBICRD,
//   BOBCARD's BOBCRD, the slice fintech's SLCEIT) is excluded.
//
// Sources (the short names used in key comments):
// - ClearSMS directory: github.com/itsluminous/ClearSMS
//   rules/sender_ids/india_sender_ids.json.gz
// - DK header list: github.com/deepakkumardk/finance-manager.mobile.react-native
//   src/module/smsSenders.json
// - PennyWise tests: github.com/sarim2000/pennywiseai-tracker
//   parser-core/src/test/kotlin
// - Mi Pay sender list: github.com/kacskrz/miui-decompiled-xml-china
//   lmi_global/InMipay/res/values/arrays.xml (bank_sms_send_id)
// - Filtrix SMS backup: github.com/mhsuhail00/Filtrix sms-*.xml, sms_data.csv
// - zenmoney sms-formats: zenmoney/sms-formats src/Citi India-in_15559/senders.txt
// - Kharcha defaults: github.com/EliteOneDev/kharcha mobile/src/lib/model.ts
// - sbi.bank.in phishing blog: https://sbi.bank.in/web/yono/blog/phishing-attacks-how-to-spot-scams-and-protect-yourself
// - axis.bank.in fraud-awareness page: https://www.axis.bank.in/fraud-awareness/prevent-frauds/kyc-and-pan-update-fraud-awareness
// - cityunionbank.bank.in security-awareness page: https://cityunionbank.bank.in/hi-in/security-awareness
// - rbl.bank.in safe-banking blog: https://www.rbl.bank.in/blog/banking/safe-banking/tips-for-identifying-genuine-bank-communications
// - ujjivansfb.bank.in customer notice: https://www.ujjivansfb.bank.in/personal
// - moneylife.in: https://www.moneylife.in/article/fraud-alert-stay-away-from-dangerous-links-in-bank-sms/70038.html
// - trak.in: https://trak.in/stories/attention-hdfc-customers-how-to-identify-fake-hdfc-smses-mails-keep-your-money-safe/
//
// Coverage: sbi, hdfc, bob and union_bank are BankCoverage.verified, proven
// by the redacted real messages in test/fixtures/sms/<bankId>.yaml (Story
// 3.12); bob and union_bank carry format rows for the messages the generic
// patterns miss. Every other bank is BankCoverage.generic. Of those, only
// icici carries format rows, for real messages the generic patterns miss or
// misread (test/fixtures/sms/icici.yaml); the rest have no format rows.
//
// Entries: 95

import '../../ledger/model/transaction_direction.dart';
import 'bank.dart';
import 'format_row.dart';

/// Every supported bank, grouped by sector in RBI order (AD-9).
const List<Bank> banks = [
  // SBI and nationalised banks (12).
  Bank(
    bankId: 'sbi',
    name: 'State Bank of India',
    sector: BankSector.publicSector,
    senderKeys: [
      'SBIINB', // Tier A: sbi.bank.in phishing blog
      'SBIPSG', // Tier A: sbi.bank.in phishing blog
      'SBIUPI', // Tier B: ClearSMS directory + Kharcha defaults
      'ATMSBI', // Tier B: PennyWise tests + ClearSMS directory
    ],
    coverage: BankCoverage.verified,
    formats: [],
  ),
  Bank(
    bankId: 'bob',
    name: 'Bank of Baroda',
    sector: BankSector.publicSector,
    senderKeys: [
      'BOBTXN', // Tier B: PennyWise tests + ClearSMS directory
      'BOBSMS', // Tier B: PennyWise tests + ClearSMS directory
    ],
    coverage: BankCoverage.verified,
    formats: [
      // "Dear BOB UPI User: Your account is credited with 200.00 on ... by
      // UPI Ref No 123456789012 AvlBal:Rs ...": no currency precedes the
      // amount, so the generic patterns miss it.
      FormatRow(
        pattern:
            r'\bYour account is credited with (\d[\d,]*(?:\.\d+)?) on .*?'
            r'\bUPI Ref No (\d+)',
        direction: TransactionDirection.credit,
        amountGroup: 1,
        referenceGroup: 2,
        confidence: 0.95,
      ),
    ],
  ),
  Bank(
    bankId: 'boi',
    name: 'Bank of India',
    sector: BankSector.publicSector,
    senderKeys: [
      'BOIIND', // Tier B: PennyWise tests + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'bom',
    name: 'Bank of Maharashtra',
    sector: BankSector.publicSector,
    senderKeys: [
      'MAHABK', // Tier B: ClearSMS directory + Mi Pay sender list
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'canara',
    name: 'Canara Bank',
    sector: BankSector.publicSector,
    senderKeys: [
      'CANBNK', // Tier B: PennyWise tests + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'cbi',
    name: 'Central Bank of India',
    sector: BankSector.publicSector,
    senderKeys: [
      'CENTBK', // Tier B: PennyWise tests + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'indian_bank',
    name: 'Indian Bank',
    sector: BankSector.publicSector,
    senderKeys: [
      'INDBNK', // Tier B: PennyWise tests + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'iob',
    name: 'Indian Overseas Bank',
    sector: BankSector.publicSector,
    senderKeys: [
      'IOBCHN', // Tier B: ClearSMS directory + Mi Pay sender list
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'psb',
    name: 'Punjab & Sind Bank',
    sector: BankSector.publicSector,
    senderKeys: [
      'PSBANK', // Tier B: PennyWise tests + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'pnb',
    name: 'Punjab National Bank',
    sector: BankSector.publicSector,
    senderKeys: [
      'PNBSMS', // Tier B: PennyWise tests + ClearSMS directory
      'PNBCCD', // Tier B: PennyWise tests + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'uco',
    name: 'UCO Bank',
    sector: BankSector.publicSector,
    senderKeys: [
      'UCOBNK', // Tier B: PennyWise tests + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'union_bank',
    name: 'Union Bank of India',
    sector: BankSector.publicSector,
    senderKeys: [
      'UNIONB', // Tier B: Filtrix SMS backup + ClearSMS directory
    ],
    coverage: BankCoverage.verified,
    formats: [
      // "A/c *1234 Debited for Rs:10.00 on ... by Mob Bk ref no ...": the
      // generic patterns read no amount after "Rs:".
      FormatRow(
        pattern:
            r'\bA/c \*(\d+) Debited for (Rs):(\d[\d,]*(?:\.\d+)?) on .*?'
            r'\bref no (\d+)',
        direction: TransactionDirection.debit,
        amountGroup: 3,
        currencyGroup: 2,
        accountGroup: 1,
        referenceGroup: 4,
        confidence: 0.95,
      ),
      FormatRow(
        pattern:
            r'\bA/c \*(\d+) Credited for (Rs):(\d[\d,]*(?:\.\d+)?) on .*?'
            r'\bref no (\d+)',
        direction: TransactionDirection.credit,
        amountGroup: 3,
        currencyGroup: 2,
        accountGroup: 1,
        referenceGroup: 4,
        confidence: 0.95,
      ),
    ],
  ),

  // Domestic private sector banks (21).
  Bank(
    bankId: 'axis',
    name: 'Axis Bank Limited',
    sector: BankSector.privateSector,
    senderKeys: [
      'AXISBK', // Tier A: axis.bank.in fraud-awareness page
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'bandhan',
    name: 'Bandhan Bank Limited',
    sector: BankSector.privateSector,
    senderKeys: [
      'BDNSMS', // Tier B: PennyWise tests + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'csb',
    name: 'CSB Bank Limited',
    sector: BankSector.privateSector,
    senderKeys: [
      'CSBBNK', // Tier B: ClearSMS directory + DK header list
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'cub',
    name: 'City Union Bank Limited',
    sector: BankSector.privateSector,
    senderKeys: [
      'CUBANK', // Tier A: cityunionbank.bank.in security-awareness page
      'CUBLTD', // Tier A: cityunionbank.bank.in security-awareness page
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'dcb',
    name: 'DCB Bank Limited',
    sector: BankSector.privateSector,
    senderKeys: [
      'DCBANK', // Tier B: ClearSMS directory + Mi Pay sender list
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'dhanlaxmi',
    name: 'Dhanlaxmi Bank Limited',
    sector: BankSector.privateSector,
    senderKeys: [
      'DHANBK', // Tier B: PennyWise tests + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'federal',
    name: 'Federal Bank Limited',
    sector: BankSector.privateSector,
    senderKeys: [
      'FEDBNK', // Tier B: PennyWise tests + ClearSMS directory
      'FEDSMS', // Tier B: PennyWise tests + ClearSMS directory
      'FEDSCP', // Tier B: PennyWise tests + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'hdfc',
    name: 'HDFC Bank Limited',
    sector: BankSector.privateSector,
    senderKeys: [
      'HDFCBK', // Tier B: moneylife.in + trak.in quoting the bank
      'HDFCBN', // Tier B: moneylife.in + trak.in quoting the bank
    ],
    coverage: BankCoverage.verified,
    formats: [],
  ),
  Bank(
    bankId: 'icici',
    name: 'ICICI Bank Limited',
    sector: BankSector.privateSector,
    senderKeys: [
      'ICICIT', // Tier B: PennyWise tests + ClearSMS directory
      'ICICIB', // Tier B: PennyWise tests + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [
      // "ICICI Bank Acct XX123 debited for Rs 1.00 on ...; PAYEE credited.
      // UPI:123456789012. Call ...": it says both "debited" and "credited",
      // so the generic patterns find its direction ambiguous.
      FormatRow(
        pattern:
            r'\bAcct\s+XX(\d+)\s+debited\s+for\s+(Rs)\s*(\d[\d,]*(?:\.\d+)?)'
            r'\s+on\s+[^;]*;\s*(.+?)\s+credited\.\s+UPI:\s*(\d+)',
        direction: TransactionDirection.debit,
        amountGroup: 3,
        merchantGroup: 4,
        currencyGroup: 2,
        accountGroup: 1,
        referenceGroup: 5,
        confidence: 0.95,
      ),
      // "INR 1.00 spent using ICICI Bank Card XX1234 on ... on MERCHANT.
      // Avl Limit: INR ...": the generic merchant patterns need "at" or
      // "from", so they read no merchant after "on" and name the bank at
      // confidence 0.45.
      FormatRow(
        pattern:
            r'\b(INR)\s*(\d[\d,]*(?:\.\d+)?)\s+spent\s+using\s+ICICI\s+Bank'
            r'\s+Card\s+XX(\d+)\s+on\s+\S+\s+on\s+([\s\S]+?)\.\s+Avl\s+Limit\b',
        direction: TransactionDirection.debit,
        amountGroup: 2,
        merchantGroup: 4,
        currencyGroup: 1,
        accountGroup: 3,
        confidence: 0.95,
      ),
    ],
  ),
  Bank(
    bankId: 'indusind',
    name: 'IndusInd Bank Limited',
    sector: BankSector.privateSector,
    senderKeys: [
      'INDUSB', // Tier B: PennyWise tests + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'idfc_first',
    name: 'IDFC FIRST Bank Limited',
    sector: BankSector.privateSector,
    senderKeys: [
      'IDFCFB', // Tier B: PennyWise tests + ClearSMS directory
      'IDFCBK', // Tier B: PennyWise tests + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'jk_bank',
    name: 'Jammu & Kashmir Bank Limited',
    sector: BankSector.privateSector,
    senderKeys: [
      'JKBANK', // Tier B: ClearSMS directory + Mi Pay sender list
      'JKCARD', // Tier B: ClearSMS directory + Mi Pay sender list
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'karnataka',
    name: 'Karnataka Bank Limited',
    sector: BankSector.privateSector,
    senderKeys: [
      'KBLBNK', // Tier B: PennyWise tests + ClearSMS directory
      'KTKBNK', // Tier B: ClearSMS directory + Mi Pay sender list
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'kvb',
    name: 'Karur Vysya Bank Limited',
    sector: BankSector.privateSector,
    senderKeys: [
      'KVBANK', // Tier B: ClearSMS directory + Mi Pay sender list
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'kotak',
    name: 'Kotak Mahindra Bank Limited',
    sector: BankSector.privateSector,
    senderKeys: [
      'KOTAKB', // Tier B: PennyWise tests + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'nainital',
    name: 'Nainital Bank Limited',
    sector: BankSector.privateSector,
    senderKeys: [
      'NTLBNK', // Tier B: ClearSMS directory + DK header list
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'rbl',
    name: 'RBL Bank Limited',
    sector: BankSector.privateSector,
    senderKeys: [
      'RBLBNK', // Tier A: rbl.bank.in safe-banking blog
      'RBLCRD', // Tier B: ClearSMS directory + Mi Pay sender list
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'sib',
    name: 'South Indian Bank Limited',
    sector: BankSector.privateSector,
    senderKeys: [
      'SIBSMS', // Tier B: PennyWise tests + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'tmb',
    name: 'Tamilnad Mercantile Bank Limited',
    sector: BankSector.privateSector,
    senderKeys: [
      'TMBANK', // Tier B: PennyWise tests + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'yes',
    name: 'YES Bank Limited',
    sector: BankSector.privateSector,
    senderKeys: [
      'YESBNK', // Tier B: PennyWise tests + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'idbi',
    name: 'IDBI Bank Limited',
    sector: BankSector.privateSector,
    senderKeys: [
      'IDBIBK', // Tier B: ClearSMS directory + Mi Pay sender list
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),

  // Small finance banks (11).
  Bank(
    bankId: 'au_sfb',
    name: 'Au Small Finance Bank Limited',
    sector: BankSector.smallFinance,
    senderKeys: [
      'AUBANK', // Tier B: PennyWise tests + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'capital_sfb',
    name: 'Capital Small Finance Bank Limited',
    sector: BankSector.smallFinance,
    senderKeys: [
      'CSFBNK', // Tier B: DK header list + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'equitas_sfb',
    name: 'Equitas Small Finance Bank Limited',
    sector: BankSector.smallFinance,
    senderKeys: [
      'EQUTAS', // Tier B: PennyWise tests + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'esaf_sfb',
    name: 'ESAF Small Finance Bank Limited',
    sector: BankSector.smallFinance,
    senderKeys: [
      'ESAFSF', // Tier B: DK header list + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'suryoday_sfb',
    name: 'Suryoday Small Finance Bank Limited',
    sector: BankSector.smallFinance,
    senderKeys: [
      'SSFBNK', // Tier B: DK header list + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'ujjivan_sfb',
    name: 'Ujjivan Small Finance Bank Limited',
    sector: BankSector.smallFinance,
    senderKeys: [
      'UJJIVN', // Tier A: ujjivansfb.bank.in customer notice
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'utkarsh_sfb',
    name: 'Utkarsh Small Finance Bank Limited',
    sector: BankSector.smallFinance,
    senderKeys: [
      'UTKSFB', // Tier B: DK header list + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'slice',
    name: 'slice Small Finance Bank Limited',
    sector: BankSector.smallFinance,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'jana_sfb',
    name: 'Jana Small finance Bank Limited',
    sector: BankSector.smallFinance,
    senderKeys: [
      'JANABK', // Tier B: PennyWise tests + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'shivalik_sfb',
    name: 'Shivalik Small Finance Bank Limited',
    sector: BankSector.smallFinance,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'unity_sfb',
    name: 'Unity Small Finance Bank Limited',
    sector: BankSector.smallFinance,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),

  // Payments banks (4 from the RBI list, then Jio from Banks in India).
  Bank(
    bankId: 'ippb',
    name: 'India Post Payments Bank Limited',
    sector: BankSector.payments,
    senderKeys: [
      'IPBMSG', // Tier B: DK header list + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'fino',
    name: 'Fino Payments Bank Limited',
    sector: BankSector.payments,
    senderKeys: [
      'FINOBK', // Tier B: DK header list + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'airtel_pb',
    name: 'Airtel Payments Bank Limited',
    sector: BankSector.payments,
    senderKeys: [
      'AIRBNK', // Tier B: DK header list + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'nsdl_pb',
    name: 'NSDL Payments Bank Limited',
    sector: BankSector.payments,
    senderKeys: [
      'NSDLPB', // Tier B: PennyWise tests + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'jio_pb',
    name: 'Jio Payments Bank Limited',
    sector: BankSector.payments,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),

  // Local area banks (2, from Banks in India).
  Bank(
    bankId: 'coastal_lab',
    name: 'Coastal Local Area Bank Ltd.',
    sector: BankSector.localArea,
    senderKeys: [
      'CLABBK', // Tier B: DK header list + ClearSMS directory
      'COSTAL', // Tier B: DK header list + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'kbs_lab',
    name: 'Krishna Bhima Samruddhi Local Area Bank Limited',
    sector: BankSector.localArea,
    senderKeys: [
      'KBSBNK', // Tier B: DK header list + ClearSMS directory
      'KBSBBK', // Tier B: DK header list + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),

  // Foreign banks (44).
  Bank(
    bankId: 'ab_bank',
    name: 'AB Bank PLC',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'amex',
    name: 'American Express Banking Corporation',
    sector: BankSector.foreign,
    senderKeys: [
      'AMEXIN', // Tier B: DK header list + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'anz',
    name: 'Australia and New Zealand Banking Group Ltd.',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'barclays',
    name: 'Barclays Bank Plc.',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'bofa',
    name: 'Bank of America National Association',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'bbk',
    name: 'Bank of Bahrain and Kuwait B.S.C.',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'bank_of_ceylon',
    name: 'Bank of Ceylon',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'bank_of_china',
    name: 'Bank of China Limited',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'scotiabank',
    name: 'Bank of Nova Scotia',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'bnp_paribas',
    name: 'BNP Paribas',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'citi',
    name: 'Citibank N.A.',
    sector: BankSector.foreign,
    senderKeys: [
      'CITIBK', // Tier B: zenmoney sms-formats + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'rabobank',
    name:
        'Cooperatieve Rabobank U.A./ Coöperatieve Centrale '
        'Raiffeisen-Boerenleenbank B.A.',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'credit_agricole',
    name: 'Credit Agricole Corporate and Investment Bank',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'ctbc',
    name: 'CTBC Bank Co., Ltd.',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'dbs',
    name: 'DBS Bank India Limited (Subsidiary of DBS Bank Ltd.)',
    sector: BankSector.foreign,
    senderKeys: [
      'DBSBNK', // Tier B: DK header list + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'deutsche',
    name: 'Deutsche Bank A.G.',
    sector: BankSector.foreign,
    senderKeys: [
      'DEUTBK', // Tier B: DK header list + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'doha_bank',
    name: 'Doha Bank Q.P.S.C',
    sector: BankSector.foreign,
    senderKeys: [
      'DOHABK', // Tier B: DK header list + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'emirates_nbd',
    name: 'Emirates NBD Bank P.J.S.C',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'fab',
    name: 'First Abu Dhabi Bank PJSC',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'firstrand',
    name: 'FirstRand Bank Limited',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'hsbc',
    name: 'Hong Kong and Shanghai Banking Corporation Limited',
    sector: BankSector.foreign,
    senderKeys: [
      'HSBCIN', // Tier B: PennyWise tests + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'icbc',
    name: 'Industrial and Commercial Bank of China',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'ibk',
    name: 'Industrial Bank of Korea',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'jpmorgan',
    name: 'J.P. Morgan Chase Bank N.A.',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'vtb',
    name: 'JSC VTB Bank',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'keb_hana',
    name: 'KEB Hana Bank',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'kookmin',
    name: 'Kookmin Bank',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'mashreq',
    name: 'Mashreqbank P.S.C',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'mizuho',
    name: 'Mizuho Bank Ltd.',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'mufg',
    name: 'MUFG Bank, Ltd.',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'natwest',
    name: 'NatWest Markets Plc',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'nonghyup',
    name: 'NongHyup Bank',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'maybank',
    name: 'PT Bank Maybank Indonesia TBK',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'qnb',
    name: 'Qatar National Bank (Q.P.S.C.)',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'sberbank',
    name: 'Sberbank',
    sector: BankSector.foreign,
    senderKeys: [
      'SBERIN', // Tier B: DK header list + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    // The RBI list marks it with `*`: a wholly owned subsidiary.
    bankId: 'sbm',
    name: 'SBM Bank (India) Limited (Subsidiary of SBM Group)',
    sector: BankSector.foreign,
    senderKeys: [
      'SBMBNK', // Tier B: DK header list + ClearSMS directory
      'SBMIND', // Tier B: DK header list + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'shinhan',
    name: 'Shinhan Bank',
    sector: BankSector.foreign,
    senderKeys: [
      'SHBIND', // Tier B: DK header list + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'societe_generale',
    name: 'Societe Generale',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'sonali',
    name: 'Sonali Bank PLC',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'standard_chartered',
    name: 'Standard Chartered Bank',
    sector: BankSector.foreign,
    senderKeys: [
      'SCBANK', // Tier B: PennyWise tests + ClearSMS directory
    ],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'smbc',
    name: 'Sumitomo Mitsui Banking Corporation',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'uob',
    name: 'United Overseas Bank Limited',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'ubs',
    name: 'UBS AG',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
  Bank(
    bankId: 'woori',
    name: 'Woori Bank',
    sector: BankSector.foreign,
    senderKeys: [],
    coverage: BankCoverage.generic,
    formats: [],
  ),
];
