# Genres and tags

One scheme for Audiobookshelf and Komga, so that filtering works the same in
both. Add a genre or tag here first, then use it.

## Rules

1. Exactly one genre per book, audiobook or series: the one it would stand
   under in a bookshop.
2. Tags only from the list below, and only if you would filter by them. Most
   entries need none.
3. No genre or tag for what the library already says, such as "Audiobook",
   "Comic" or "Manga".

## Genres

| Genre | Use it also for |
| --- | --- |
| Fantasy | Epic Fantasy, High Fantasy, Magic |
| Science Fiction | Dystopian, Science Fantasy |
| Humor | |
| Mystery & Thriller | |
| Romance | |
| Historical Fiction | |
| Religion & Spirituality | Books mainly about faith, also as fiction |
| Nonfiction | Politics, Science & Technology, Sports & Fitness |

Labels such as Fiction, General, Classics, Adventure, Children's Fiction, Middle
Grade or Young Adult say little about the content or only name the age group;
use the genre from the list that fits best.

## Tags

| Tag | Use it for |
| --- | --- |
| Translated | Books not in their original language; not used in Komga, where it would fit almost everything |
| Dramatized | Audiobooks with a full cast or sound effects |
| Progression Fantasy | Characters grow stronger step by step |
| Web Novel | First published online as a series, or based on one |
| Dark Fantasy | Grim or violent fantasy |
| Cultivation | Chinese-style martial or spiritual progression |

## Keeping them clean

Komga sets both per series. Komf would add many of its own; to stop that, turn
them off for the provider in `APPDATA_ROOT/komf/config/application.yml` and run
`task komga:restart`:

```yaml
metadataProviders:
  defaultProviders:
    mangaUpdates:
      seriesMetadata:
        genres: false
        tags: false
```

In Audiobookshelf, check the genres after matching a book, since the match can
bring in others.
