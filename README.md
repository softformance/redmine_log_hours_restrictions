# Redmine Log Hours Restrictions

A Redmine plugin that controls **when** a user is allowed to log time,
by validating the `spent_on` date of every time entry.

## Why this exists

Time entries are the basis for client invoicing. When people log hours days or
weeks after the fact, two things go wrong:

* the numbers stop reflecting what actually happened, because detail is
  reconstructed from memory;
* invoices and reports that were already produced have to be reopened, since
  hours keep appearing against periods that were considered closed.

This plugin closes the window. By default a user may only log time for the
current day, which keeps the data accurate and makes a reporting period final
once it has passed.

## How it works

The plugin adds a validation to the `TimeEntry` model. On every save (from the
web UI, the REST API, or the bulk edit form) the entry's `spent_on` date is
compared against today. If a restriction applies, the entry is rejected with a
message on `:base` and nothing is written.

There are no permissions or role exceptions: the rules apply to every user,
administrators included.

## Settings

Configured under **Administration -> Plugins -> Redmine Log Hours Restrictions**.

| Setting | Rejects a time entry when |
|---|---|
| `do_not_track_in_future` | `spent_on` is after today |
| `do_not_track_past_hours` | `spent_on` is before today |
| `do_not_track_hours_for_the_past_week` | `spent_on` is before this Monday |
| `do_not_track_hours_for_the_past_month` | `spent_on` is before the 1st of this month |
| `do_not_track_on_saturday` | `spent_on` is this Saturday |
| `do_not_track_on_sunday` | `spent_on` is this Sunday |

All four date settings default to `true`; the two weekend settings default to
unset.

### Important: the past-date settings override each other

The three past-date checks are written as a single if/elsif chain, so only the
first enabled one is ever evaluated. With `do_not_track_past_hours` enabled,
the week and month settings have no effect at all, because any date they would
reject is already rejected as being before today.

In other words, enabling everything gives you the strictest rule: today only.
To allow logging within the current week, `do_not_track_past_hours` must be
turned off. The same applies to the Saturday and Sunday pair.

This is how the plugin has always behaved. It is documented here because
the settings page does not make it obvious.

## Compatibility

| Plugin version | Redmine | Rails |
|---|---|---|
| 1.0.0 | 7.x | 8.1 |
| 0.0.3 (tag `redmine-4.x`) | 4.x | 5.2 |

## Installation

    cd /path/to/redmine/plugins
    git clone https://github.com/softformance/redmine_log_hours_restrictions.git
    cd .. && touch tmp/restart.txt

The plugin has no database migrations and no assets.

## Changelog

### 1.0.0

Support for Redmine 7 / Rails 8.1. No change to the restriction rules.

* Removed `require_dependency 'time_entry'`, which no longer resolves in
  modern Rails and prevented the plugin from loading.
* Removed the `unloadable` call, removed from Rails years ago.
* Renamed `lib/time_entry_restrictions_patch.rb` to
  `lib/time_limit_time_entry_patch.rb` so the filename matches the module it
  defines, which Zeitwerk requires in order to autoload it.
* Moved the model patching out of the library file and into `init.rb`.

### 0.0.3 and earlier

Initial implementation for Redmine 4.x: the six settings above and the
`TimeEntry` validation. See the `redmine-4.x` tag for the last version that
runs on Rails 5.2.
