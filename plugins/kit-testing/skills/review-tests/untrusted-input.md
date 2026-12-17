# Untrusted text: what its tests need (`review-tests` sections 1 and 2)

For code that redacts, masks, parses, or exports text a user or another system
supplies: logs, pasted reports, uploaded files, headers. Each check below found a
real fault in one repo that the existing tests passed.

## Redaction and masking

- **Redacting twice gives the same result.** Run every sample through twice, and all
  of them together in one document. A second pass finds rules that match what the
  first pass left next to its placeholder: in one repo `Authorization: Basic ` in
  front of a placeholder made the scheme word the "secret".
- **Put every secret sample in every field the output has**, and search every
  output for it: each export format, and the file names too.
- **"Nothing unredacted can reach an exporter" needs a run-time check**, not only a
  type: a cast or a spread copy gets past a branded type. Have the redaction step
  record what it returns (a `WeakSet` in JavaScript) and freeze it to every depth;
  have each exporter refuse what isn't recorded; and build the result from the
  validator's own copy, so unknown keys can't ride along into a JSON export. Test the
  copy, a JSON round trip, and a cast.
- **Formats from vendor docs:** they give a secret's prefix and rarely its length or
  alphabet, and those change. Match the documented prefix with a wide length range,
  and note which source each pattern came from.

## Hostile input and timing

- **Give every function that takes the text a long-input case**, not only the
  detection rules: in one repo the rules had them, the exporter that formats the same
  text didn't, and CodeQL's "polynomial regular expression" alert found two trimming
  patterns there taking 3 to 4 seconds on 100,000 spaces. Prefer splitting or an index
  loop to a trimming pattern that can start at every position; bound every quantifier.
- **Size the input so the broken pattern takes several times the limit.** A
  quadratic rule took about 0.9 s at 100,000 characters against a 1 s limit, so the
  test passed with the guard removed until the input was four times longer. Prove
  each case with a mutation that removes the guard (`<this skill's base directory>/mutation.md`).
- **Make each start fail.** A rule that can begin again inside its own match needs an
  input where every attempt fails late (`ghp_-.` repeated, not `ghp_.`): the first
  hostile case matched on its first try and hid a 37-second run.
