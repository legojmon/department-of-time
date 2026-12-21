class_name ObjectClass
## How a registered object responds to time (docs/design/10-time-exchange.md §4).
##
## The kind decides the rules the ledger applies: [constant Kind.IRREVERSIBLE] objects never
## give back time they hold, and [constant Kind.PERSON] objects start behind the T-01 safety
## lock. The other kinds differ only in how they look at a given age.

## [constant Kind.BREAKABLE]: rewinding repairs it (a fallen cabinet, a broken bridge).
## [constant Kind.CONSUMABLE]: rewinding refills it (ice, candles, food).
## [constant Kind.GROWING]: grows, peaks, then withers (plants, cheese).
## [constant Kind.DEVICE]: moves while it receives time (doors, lifts).
## [constant Kind.STORAGE]: only its hands turn (clocks); a small, rare buffer.
## [constant Kind.IRREVERSIBLE]: time spent on it is gone (burnt paper, eaten food).
## [constant Kind.PERSON]: people; locked until the end of act 2.
enum Kind { BREAKABLE, CONSUMABLE, GROWING, DEVICE, STORAGE, IRREVERSIBLE, PERSON }
