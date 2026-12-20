# More lenses, by the kind of code

For `audit-pr` section 3: lenses 1 to 9 are shaped for an app with screens, and in a
library or a CLI several have nothing to look at. Go through each of these that fits
what the diff changed, and write down what you checked, as for the others.

## Code that validates or parses input

A schema, a validator, a parser, a config loader. Feed it, by hand or in a scratch
script, what it should refuse:

- **Tags and encodings the format allows:** a YAML tag (`!!binary`, `!!str`), an
  escape, a BOM, another Unicode normal form. In one repo a YAML `!!binary` key
  decoded to the name of a real field and validated as that field, the audit's one
  code bug, found by probing by hand after two reviews.
- **Each limit, at it and one past it:** lengths, counts, nesting depth, a number
  past what the target type holds (a float where an integer goes, 2^53 + 1).
- **The rules kept in data** (a schema's pattern, a config's limit): remove each and
  see which test fails (the mutation table in `kit-testing:review-tests`, if it's
  enabled).
- **Its output fed back:** what it writes, it should read back unchanged.
- **A change to a format others read:** the version rule, and the schema, type, doc,
  and example agreeing (`work-step`'s `published-format.md`: load `work-step` only to
  open it at that skill's base directory with Read, not by searching).

## Code that records what it built

A lock file, a digest, a manifest, a cache key. Both probes need the real tool, and
neither shows in a diff:

- **Change the input while it runs**, then read what it recorded against what it
  built. In one repo a lock file named one commit for two images built from
  different commits.
- **Use the older record after a newer run.** In the same repo a rebuild made the
  earlier lock's image impossible to run, after two reviews.

## Code that builds a container image

A Dockerfile, a build argument, a file copied into an image, a program that builds
images of other projects. Read `work-step`'s `container-image.md` (load `work-step`
only to open it at that skill's base directory with Read, not by searching) and check
the diff against it. The probes that need the built image:

- **Run it as the user it runs as** and read what the program loaded; try each thing
  it must refuse (a write to a protected file, an update).
- **`docker history --no-trunc`** on the built image: no secret in a build argument or
  a layer.

## A control that replaces itself when pressed

A "Keep" button replaced by "Redact", an "Add" that becomes "Remove": the pressed
element unmounts and keyboard focus drops to the page body, and no behavior test
notices, since none asks where focus is. Press each such button with the keyboard
and read `document.activeElement` afterwards; it should be on what the row offers
next. In one repo three buttons in one list did this.

## Set-up that runs on import

Registering a library's parts, a global plugin, a polyfill: when the diff moves or
adds one, delete the import and run the suite. The tests around it usually mock the
module that imports it, so in one repo removing such an import from two components
passed all 2,000 tests. The fix is a test that imports the module alone and checks
the set-up happened. The trap in resetting it between cases: load `kit-testing:review-tests` (if it's enabled) only to open `mutation.md` at that skill's base directory with Read, not by searching.
