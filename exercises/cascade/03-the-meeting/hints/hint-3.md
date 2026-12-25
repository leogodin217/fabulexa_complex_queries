# Hint 3: ordered earlier

This is nearly the query of 2a. The same join and the same comparison of the two
months stay. What changes is the side you look from: now you stand in the month of the
bill, and look back.

- **The dates.** Ask for July to September in `issued_at` only. The orders on the
  line of July were placed in June. A filter on `placed_at` would lose them.
- **The month of the line** is the month of the bill, `month(i.issued_at)`. That is
  where Philip has it.
- **The amount** is the goods again: `o.amount_cents`, from the order. The amount on
  the bill has the delivery charge in it. The delivery charges have a query of their
  own, and nothing may be counted twice.

Then compare: August in 2a and September in 2b are the same orders, once as they leave
and once as they arrive.

Next: hint 4 is about the delivery charges, and about a bridge that does not close.
