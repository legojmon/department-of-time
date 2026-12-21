# art/review: the review queue

New images land here, each with a `*.prov.json` sidecar whose `review.status` is `pending`:
from `imagegen.py run --send` (OpenAI API), `imagegen.py record` (connectors, ChatGPT, hand-made),
`imagegen.py human-edit --file` and `imagegen.py compose` (derived assets).

```
python tools/imagegen/imagegen.py queue                 # list what is waiting
python tools/imagegen/imagegen.py sheet --queue [--luma]  # one picture of the queue -> art/_sheets/queue.jpg
python tools/imagegen/imagegen.py review approve ASSET --by NAME [--check KEY ...|--all-checks] [--note ...]
python tools/imagegen/imagegen.py review reject  ASSET --by NAME --note "why"
```

- **approve** moves the image and its sidecar to the request's `out_dir` (committed; images via Git LFS).
- **reject** moves the sidecar to `<out_dir>/rejected/` (committed: the record of what was tried) and the
  image to `art/review/rejected/` (git-ignored; delete it whenever you like).

Everything in this folder except this file is git-ignored: the queue is local working state.
