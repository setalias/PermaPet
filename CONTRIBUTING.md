# Contributing

## Commit authorship

Every commit is authored and committed as Sandy Lee, with the GitHub noreply email that the existing commits in this repository use (`git log -1 --format='%an <%ae>'`). Set it before committing:

```
git config user.name "Sandy Lee"
git config user.email "$(git log -1 --format=%ae)"
```

Claude never appears as a commit author or committer. When Claude helped, it is credited only with a trailer at the end of the commit message:

```
Co-Authored-By: Claude <noreply@anthropic.com>
```
