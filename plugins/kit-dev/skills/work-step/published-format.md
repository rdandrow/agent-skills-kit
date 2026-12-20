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
first version found ten inputs its validator accepted, after 44 tests had passed.
What got past it and others (a
`Date` or a `Map` passing as an object, a YAML tag turning a key into another field,
a parser that throws after reporting nothing, input text printed raw in an error) is
in `audit-pr`'s `lenses.md`, **Code that validates or parses input** (load `audit-pr`
only to open it at that skill's base directory with Read, not by searching), and in
`kit-testing:review-tests`' `untrusted-input.md` (if it's enabled, opened the same
way). Go through both for a new format or parser, and for a new kind of field.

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
