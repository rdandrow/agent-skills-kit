# Changing a published format

Read this from `work-step` step 4 when the item adds, changes, or removes a field or
a type in a format the project publishes (a config file people write, a lock file, a
log or event line, an export, a saved file the app reads back), or adds a format.
The profile's **Stack → Published formats** names each one: its schema, its doc,
its type in code, its tests, and its version rule.

A published format is a contract with every file already written in it and every
program that reads it. One change touches several files that must agree, and the
tests catch most disagreements only if the change is made in the order below.

## 1. Decide whether the version changes

Read the format's version rule (the profile's line, or the doc's section on
versions) before writing anything.

- **Before the first release, or before the first real file exists,** a version may
  change in place, if the rule says so. Say in the PR that it did.
- **After that, a change that makes a valid file invalid, or changes what a field
  means,** gets a new version. Files in the old version keep working: the reader
  upgrades them on read (in one repo, version 1 files, from before a new field, are
  upgraded first so saved files keep opening), or the old schema stays and is still
  read. A file in a version newer than the reader knows is refused with a message,
  not read as the latest.
- **An added optional field** usually needn't change the version, if readers ignore
  what they don't know, or the schema allows it. Check which: a closed schema
  (`additionalProperties: false`) refuses it in older readers.
- **A default is part of the contract.** Changing one changes every file that left
  the field out. That's the owner's decision: ask.

## 2. Change these together, in one commit

1. **The test first**, in the format's tests: a case for the new field or rule, run
   and seen to fail. Where the tests keep their own list of every field, or a case per
   pattern or limit, add to the list too: a list read from the schema itself checks
   nothing (load `kit-testing:review-tests`, if it's enabled, only to open
   `quick-checklist.md` at that skill's base directory with Read, not by searching).
2. **The schema.** Every object states its type and closes itself where the format
   says unknown fields are refused. A patterned string gets a description in plain
   words, and the error message shows it: a pattern alone tells the file's writer
   nothing.
3. **The type in code.** Nothing usually checks it against the schema, so read the
   two side by side, or generate one from the other.
4. **The doc's table row:** the field, its type, whether it's required, its default.
5. **The doc's example**, which shows every field (or every kind of line).
6. **A rule the schema can't express** (one field compared with another, a real date
   rather than digits in the right places) goes in the validator after the schema
   check, with its own test.

## 3. Refuse what the validator lets through

A schema checks the shape of plain data. In one repo a review of a new format's
first version found ten inputs its JSON Schema validator accepted, after 44 tests had
passed. Try each of these on a new format or parser, and on a new kind of field:

- **A value that isn't plain data:** a `Date`, a `Set`, a `Map` passes `type: object`
  with no fields. Where callers pass values and not only text, walk the value before
  validating it and allow only plain objects, arrays, strings, finite numbers,
  booleans, and null, at every depth.
- **A value that contains itself** (`a.self = a`) overflows that walk, and anything
  else that walks it. Track the objects on the current path (add on the way in, remove
  on the way out) and refuse one that is its own ancestor: a set of every object seen
  would also refuse `{a: x, b: x}`, which is valid.
- **Field names every object inherits** (`constructor`, `toString`, `__proto__`).
  `additionalProperties: false` refuses them; `unevaluatedProperties: false` didn't,
  in that repo's validator.
- **A parser that reads the text another way:** a `%YAML 1.1` directive changes the
  YAML rules, and a JSON parser may keep the last of two equal keys. Refuse both.
- **A parser that fails after reporting nothing** (a call after a clean parse that
  throws, a warning sent to a side channel and not returned): wrap it, and return an
  error that names the file.
- **An error message that fails to build** (a serializer that throws on a big integer
  or a value that contains itself), or that prints text from the file raw.
- **Nesting deep enough to overflow the stack** in code that walks a value by calling
  itself.
- **A pattern that checks layout only:** digits in the right places aren't a date.
- **A validator that ignores what it can't apply:** Ajv 8 by default only logs a
  keyword that can't apply to the declared type (`strictTypes: "log"`, in its source),
  so the schema checks less than it says. `strict: true` makes that an error; look for
  the same setting in other validators.

Then go through two more lists, for a new format or parser and for a new kind of
field: `audit-pr`'s `lenses.md`, **Code that validates or parses input** (a YAML tag
turning a key into another field, the bug one audit found after two reviews; each
limit at its edge), and `kit-testing:review-tests`' `untrusted-input.md` (escaping
what's printed). Load `audit-pr` only to open its file at that skill's base directory
with Read, not by searching, and `kit-testing:review-tests` (if it's enabled) only to
open its file at that skill's base directory with Read, not by searching.

## 4. Check it

- **Tests that tie the doc to the schema:** the doc's example validates; every schema
  field has a table row and every row a schema field; the stated defaults are the
  schema's. If the repo has none of these, add them with the first change.
- **Each limit at its edge** (a length, a range, a count), from a list in the tests,
  not read from the schema: change a limit and the list changes in the same commit.
- **Break the new rule** (remove it from the schema, or from the validator) and watch
  its test fail (step 5).
- **Run the program on a file that uses the field and on one that gets it wrong,**
  and read the error as the person who wrote the file would.
- **`git grep -n '<field>'`** across the repo: plans, docs, and the README name
  fields too (step 7).
