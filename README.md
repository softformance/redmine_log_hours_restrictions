# Redmine Log Hours Restrictions

A Redmine plugin that does two things with time entries:

1. controls **when** a user is allowed to log time, by validating the
   `spent_on` date of every time entry;
2. limits users in the `Clients` group to **billable** time entries, on the
   server, everywhere Redmine shows hours.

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

## Clients only see billable hours

Since 1.1.0 a user who belongs to the `Clients` group can only reach time
entries whose `Billable?` field is `billable`. Everyone else is unaffected.

| Place | What a client gets |
|---|---|
| Issue page, `Total spent time` | the billable total, equal to `Billable time` |
| Issue page, `Spent time` tab | billable entries only |
| Issue lists, spent time columns and totals | billable hours only |
| Project overview, `Spent time` | billable hours only |
| Version page, `Spent time` | billable hours only |
| Time entries list and report, and their CSV and Atom exports | billable entries only |
| Activity page | billable entries only |
| REST API | billable entries only |
| A non-billable entry opened directly by id | 403 |

### How it works

Redmine sends nearly every read of time entries through
`TimeEntry.visible_condition`. `lib/client_billable_time.rb` adds one SQL
condition to it for users in `Clients`, and makes the same check in
`TimeEntry#visible?`. `Version#spent_hours` does not use that condition in
Redmine core, so it is patched separately.

Things to know:

* The names `Clients`, `Billable?` and `billable` are constants at the top of
  that file. Renaming the group in Redmine **switches the restriction off**;
  renaming the field makes clients see no hours at all.
* Entries with no `Billable?` value, which exist from before the field was
  introduced, are treated as not billable. The `Billable time` formula does the
  same, so the two totals agree.
* `Billable time` is a stored value made by adding up unrounded hours, so on
  issues with many entries it can differ from the total by a few hundredths of
  an hour.
* Sorting an issue list by spent time still orders by all hours in Redmine
  core. The hours displayed are billable only.
* An administrator who is also in `Clients` is restricted too.

## Related: the billable / non-billable setup

The fields and page scripts below are **configured in Redmine, not shipped with
this plugin**. The restriction above depends on them, and they are written down
here because there was nowhere else documenting them.

They are built from three custom fields and two other plugins:
[computed_custom_field](https://github.com/dpalic/redmine_plugin_computed_custom_field),
which turns the two issue fields into calculated totals, and
[view_customize](https://github.com/onozaty/redmine-view-customize), which
holds the JavaScript and CSS that reshape the pages.

### The pieces

| Piece | Type | Purpose |
|---|---|---|
| `Billable?` | time entry custom field, list `billable` / `non-billable`, default `billable` | marks each individual time entry |
| `Billable time` | issue custom field, **computed** | billable total for the issue, shown to everyone |
| `Non-billable time` | issue custom field, **computed**, visible only to the `Employee` role | internal total, hidden from clients by Redmine itself |
| `Clients` | Redmine **group** | every client user belongs to it; all the JavaScript keys off membership in this group |

Note that `Employee` is a role and `Clients` is a group. They are different
kinds of object in Redmine and are not opposites of each other.

### How the totals are calculated

`Billable time` and `Non-billable time` are not typed in by hand. Each one
carries a Ruby formula, evaluated by the computed_custom_field plugin, which
sums the hours of the issue's time entries whose `Billable?` value matches:

    result = time_entries.to_a.sum { |te| te.custom_field_value(6) == 'billable' ? te.hours : 0 }

The formula then does the same sum across the issue and all of its
descendants. When the descendant total is larger than the issue's own, it is
appended in brackets, so the field reads something like `6.00 h (Total:
18.00 h)`.

This means **computed_custom_field cannot be removed**. Without it both fields
go blank and every billable total in the instance disappears, even though
nothing in Redmine's own configuration marks the fields as special — their
`field_format` is an ordinary one, and the formula lives in columns that the
plugin adds to the `custom_fields` table.

### What the view_customize rules do

**On an issue page** the spent-time label is relabelled to `Total spent time`
and the `Billable?` field is moved next to the hours. For a user in `Clients`,
the `Billable?` field is removed from view and the `Billable time` value is
turned into a link to that issue's time entries. `Total spent time` is shown to
everyone; for a client the server has already reduced it to billable hours.

**On the time entries list and report**, a user in `Clients` gets a filter
applied for them: a hidden filter row for `Billable?` is injected into the
query form, set to `billable`, and the form is submitted automatically with
`$('#query_form').submit()`. (It used to click the Apply button through CSS
classes that only the old theme had. On Redmine 7 that left clients with a
blank page.) The `Billable?` option is also removed from the filter dropdown,
so they cannot easily add it back. Users outside the group simply have that
hidden row removed.

**On the time entry form**, the `Billable?` field is moved next to the hours
field, and hidden entirely for users in `Clients`.

Two of the rules are CSS that sets `body { display: none }`. The matching
JavaScript calls `$('body').show()` when it has finished. This hides the page
until the rewriting is done, so a client never sees the unfiltered version
flash up before the script runs.

### What enforces what

* Non-billable **time entries** are kept from clients by this plugin, on the
  server.
* The `Non-billable time` **issue field** is restricted to the `Employee` role
  by Redmine's own custom field visibility, also on the server. Do not give a
  client the `Employee` role.
* The view_customize rules run in the browser and are presentation only. If
  they fail, the page may look wrong, but no non-billable hours are exposed.

## Compatibility

| Plugin version | Redmine | Rails |
|---|---|---|
| 1.1.0 | 7.x | 8.1 |
| 0.0.3 (branch `redmine-4.x`) | 4.x | 5.2 |

## Installation

    cd /path/to/redmine/plugins
    git clone https://github.com/softformance/redmine_log_hours_restrictions.git
    cd .. && touch tmp/restart.txt

The plugin has no database migrations and no assets.

## Changelog

### 1.1.0

* Users in the `Clients` group only see billable time entries. Enforced on the
  server for issues, lists, reports, exports, project overview, versions,
  activity and the REST API.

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
`TimeEntry` validation. See the `redmine-4.x` branch for the last version that
runs on Rails 5.2.
