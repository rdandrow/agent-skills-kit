# Untrusted text: what its tests need (`review-tests` sections 1 and 2)

For code that redacts, masks, parses, exports, or prints in an error or log text a
user or another system supplies: logs, pasted reports, uploaded files, headers, a
path or key the user typed. Each check below found a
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
- **Secrets in their encoded forms.** Text that travels in URLs (a HAR's requests,
  logged links) holds secrets percent-encoded (`qa%40example.test`), and rules written
  for the raw form miss them. Test each known secret encoded too: as
  `encodeURIComponent` does, and as a URL serializer does (in an `http` URL's query
  it writes `'` as `%27`, which `encodeURIComponent` leaves alone; checked with Node's
  `URL`), and in a query parameter no token rule covers (`?email=`). In one repo `/code-review` found
  encoded emails leaving in an exported HAR that a fixture had passed only because
  `token=` triggered another rule.
- **What text redaction can't see.** When an export must strip image metadata or an
  SVG's title and comments, feed it an image that carries a known secret there (a PNG
  with a `tEXt` chunk built at run time, its checksum from `zlib.crc32`, in Node 20.15,
  22.2, and later; an SVG with the secret in `<title>`) and scan every exported file's
  bytes as latin1 for it. In one repo a spec of the text fields passed with the
  re-encode skipped; this one failed.
- **Text with a grammar (JSON, a HAR) masked as plain text can stop parsing:** a
  pattern takes an escape's backslash into the value and leaves a bare quote. Parse
  the output back in a test, with quotes and backslashes in the values, and fuzz it:
  the output parses, and a second run changes nothing. When fixing it, match against
  the text with each escape replaced by its character, map positions back, and
  replace only inside strings (in one repo scanning each string alone was 13 times
  slower and lost rules that read a key with its value).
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

## Text that comes back in an error or a log line

User-supplied text echoed in a message (a path, a key, a parser's message that
repeats the input) can forge the tool's own output: a newline starts a line that
reads like the tool's, an escape sequence drives the terminal, and a direction
override or zero-width character makes the line display differently from what it
says. In one repo a key holding a newline printed `<file>: valid` inside the error
list, and three review rounds found more parts still printed raw.

- **Escape by Unicode property, not a hand-made list**, where the message is built so
  every caller gets it: for example
  `/[\p{Cc}\p{Cf}\p{Zl}\p{Zp}\p{Cs}\p{Default_Ignorable_Code_Point}]/gu`, each
  match written out by code point. Double the backslashes in raw text first, so it
  can't spell out an escape of its own. Cover every printed part: the path the user
  gave, a system error's message, a parser's message.
- **Test one character of each kind against a list the test keeps**, not against the
  escaping function. Write those characters from code (`String.fromCodePoint(0x2028)`),
  not as escapes typed into a file: an escape typed through a tool call can land as
  the character itself, which reads the same in a diff and, in a regex literal, ends
  the line (in one repo twice in one review: a syntax error, then two tests silently
  testing something else). Scan a test file's bytes for such characters after writing
  it.
