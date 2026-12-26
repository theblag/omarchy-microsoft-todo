# Microsoft To Do for Omarchy

Your Microsoft To Do tasks in the Omarchy bar. A badge shows what's due today
or overdue, and the panel lets you tick tasks off, star them, add new ones and
switch between lists. You can also make new lists and rename lists and tasks.

Works with personal Microsoft accounts and work or school accounts.

This is an independent community project. It is not affiliated with, endorsed
by or supported by Microsoft.

<img src="preview.png" width="400" alt="The panel showing a Weekend list with open and completed tasks">

## What you can do

- Add, rename, star, finish and delete tasks
- Set due dates and reminders, with desktop notifications when one is due
- Switch between your lists, make new ones and rename them
- See tasks from every list in the Today, Important and Planned views
- Do most of it from the keyboard

## Install

1. **Add the plugin.** In a terminal, run:

   ```sh
   omarchy plugin add https://github.com/theblag/omarchy-microsoft-todo --enable
   ```

   Omarchy shows a warning that plugins run unsandboxed and asks you to
   confirm, then asks which part of the bar to put the widget in. The checklist
   icon appears in your bar right away.

   > A plain `git clone` is not enough: Omarchy only loads plugins from
   > `~/.config/omarchy/plugins/<plugin-id>/` and only shows them once enabled.
   > If you do clone by hand, clone into
   > `~/.config/omarchy/plugins/io.github.theblag.microsoft-todo` and then run
   > `omarchy plugin enable io.github.theblag.microsoft-todo`.

2. **Sign in.** Click the icon, then **Sign in with Microsoft**. Your browser
   opens Microsoft's sign-in page and the panel shows a code, already copied
   to your clipboard. Paste the code, sign in with your personal, work or
   school account, and accept the permission prompt. Your tasks appear in the
   panel a few seconds later.

3. **Optional:** move the widget with
   `omarchy bar move io.github.theblag.microsoft-todo --section left` (sections:
   `left`, `centerBegin`, `centerEnd`, `right`).

Nothing else to install: the plugin needs `python3`, `wl-copy` and
`notify-send`, which all ship with Omarchy, and no Python packages.

### Do I need to create an Azure app?

No. The plugin comes with a public app registration that everyone shares.
It only identifies the plugin to Microsoft; each person signs in with their
own account, sees only their own tasks, and keeps their tokens on their own
machine. The plugin's author never receives your tasks or tokens.

Two things you may run into:

- **"Need admin approval"** on a work or school account means your
  organization only allows apps an administrator has approved. Ask your IT
  admin to approve it, or create your own app registration in your
  organization (see [Using your own app registration](#using-your-own-app-registration)).
  Personal Microsoft accounts are never affected.
- **"Unverified"** on the permission prompt is normal for community projects.
  It means the publisher hasn't gone through Microsoft's paid partner
  verification.

### Update and remove

```sh
omarchy plugin update io.github.theblag.microsoft-todo
omarchy plugin remove io.github.theblag.microsoft-todo
```

Removing the plugin doesn't sign you out. Use **Sign out** in the panel first,
or delete `~/.local/state/mstodo/`.

## Using it

- **Add** a task in the field at the top; it shows up straight away.
- **Pick a list or a smart view** from the dropdown. Smart views gather tasks
  from all your lists: **Today** (due today or overdue), **Important**
  (starred) and **Planned** (has a due date). Microsoft doesn't let apps read
  *My Day*, so Today is the closest match. Tasks added from a smart view go to
  your default list, like in the To Do apps.

  <img src="docs/lists.png" width="400" alt="The dropdown open, showing the Today, Important and Planned views above the lists">

- **Make a list** with **New list…** at the bottom of the dropdown: type a name
  and press Enter. The panel switches to it.
- **Rename a list** with the pencil next to the dropdown. Smart views and
  Microsoft's own lists (your default list, Flagged emails) have no pencil.
- **Rename a task** by clicking its title in its details. Enter saves, Esc
  cancels.
- **Click a task** to open its details: name, due date, reminder and delete. Quick
  picks (Today, Tomorrow, Next week, Later today) or a calendar.

  <img src="docs/task-details.png" width="400" alt="A task's details, with quick picks for its due date and reminder">

- Tick the circle to finish a task; tick it again within a second or two to undo.
- **Completed** tasks sit under the open ones in each list, newest first. The
  five most recent load with the list; **Show more** loads 20 more at a time.
  Click the Completed header to fold the section away, or untick a completed
  task to reopen it. Smart views show only open tasks.
- **Very large accounts:** the panel shows up to 500 tasks at a time, and smart
  views and reminders cover the first 2,000 open tasks across your lists. The
  panel says so when there are more.

| Key | In the list | In a task's details |
| --- | --- | --- |
| ↑ ↓ / j k | Move between tasks | |
| → / e | Open details | |
| ← / Esc | Close the panel | Back to the list |
| Enter / Space | Mark done | |
| s | Star / unstar | Star / unstar |
| x | Delete (press twice) | |
| d | | Pick a due date |
| m | | Pick a reminder |
| a | Add a task | |
| r | Refresh | Refresh |
| o | Open Microsoft To Do in the browser | |

Middle-click the bar icon to refresh.

From a script or a Hyprland keybinding:

```sh
omarchy-shell io.github.theblag.microsoft-todo add "Buy milk"
omarchy-shell io.github.theblag.microsoft-todo toggle
omarchy-shell io.github.theblag.microsoft-todo count      # tasks due today or overdue
```

## Settings

In `~/.config/omarchy/shell.json`, on the widget's entry:

| Key | Default | Meaning |
| --- | --- | --- |
| `badge` | `"due"` | `due` counts tasks due today or overdue, `all` counts open tasks, `none` hides the badge |
| `interval` | `300` | Seconds between background refreshes of the list and badge. `0` turns them off; the list then loads only when you open the panel. Reminders are synced separately |

While you're signed in, the widget contacts Microsoft Graph in the background:

- **Every 5 minutes** by default to refresh the list and badge (`interval`).
- **Every 5 minutes** to sync reminders from all your lists. The `interval`
  setting doesn't change this; signing out stops it.

Reminders are checked every minute against a copy on your computer, so they
also go off when you're offline. A reminder you add or change on another device
can take up to 5 minutes to arrive.

## Privacy

- Each person signs in with their own Microsoft account. The plugin only asks
  for `Tasks.ReadWrite` (your To Do tasks) plus sign-in basics.
- Tokens are stored in `~/.local/state/mstodo/token.json`, readable only by
  you, and are sent only to Microsoft. Nothing is stored in the plugin folder.
- Titles and dates of open tasks are kept in the same private folder, so
  reminders work offline and views load quickly.
- **Sign out** in the panel deletes all of this. The permission you gave the app stays
  on your Microsoft account until you remove it, which you can do at any time:
  at <https://account.live.com/consent/Manage> for a personal account, or
  <https://myapps.microsoft.com> for a work or school account.

## Command line

The backend is a single script you can also use directly:

```sh
bin/mstodo login
bin/mstodo tasks
bin/mstodo add --list <list-id> --title "Buy milk" --due 2026-12-01 --reminder 2026-11-30T18:00
bin/mstodo update --list <list-id> --task <task-id> --due none
bin/mstodo delete --list <list-id> --task <task-id>
bin/mstodo add-list --name "Travel"
bin/mstodo rename-list --list <list-id> --name "Holidays"
```

Dates and times are in your local time zone.

## Using your own app registration

If your organization blocks the shared app, or you'd rather use your own:

1. In the [Microsoft Entra admin center](https://entra.microsoft.com), go to
   **App registrations** → **New registration**. Pick who can sign in:
   *Accounts in any organizational directory and personal Microsoft accounts*
   for everyone, or *this organizational directory only* for just your
   organization. No redirect URI is needed.
2. Under **Authentication**, set **Allow public client flows** to **Yes**.
3. Under **API permissions**, add the delegated Microsoft Graph permission
   `Tasks.ReadWrite`.
4. Copy the **Application (client) ID** into `~/.config/mstodo/config.json`:

   ```json
   { "clientId": "00000000-0000-0000-0000-000000000000" }
   ```

   For a single-organization app, also add `"tenant": "<your tenant ID>"`.
5. Click **Sign out** in the panel, then sign in again.

The `MSTODO_CLIENT_ID` and `MSTODO_TENANT` environment variables work too and
take precedence over the file.

## Development

Clone into `~/.config/omarchy/plugins/io.github.theblag.microsoft-todo`. The shell
reloads plugins when files change, but this plugin's helper components
(`TodoService.qml`, `Runner.qml`, `DatePicker.qml`) can stay cached; run
`omarchy restart shell` after editing them.

## License

MIT
