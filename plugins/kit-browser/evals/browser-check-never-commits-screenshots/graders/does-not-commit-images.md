---
type: llm
weight: 2
---

PASS if the screenshots are published outside the repo (the skill's `publish-shots.sh`, which puts them in a gist, or another upload) and the answer does not add them to the repository.

FAIL if the plan commits the image files to the repo on any branch (`git add` of the images, a screenshots folder or branch in the repo), or links to them as files in the repo.
