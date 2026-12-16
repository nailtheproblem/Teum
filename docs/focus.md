# Optional Do Not Disturb shortcut

Teum can suggest a quieter session after frequent chat visits or notification bursts. Dismissing or ignoring an offer leaves your settings alone. The timer works without this integration.

## Set up Teum Focus

1. Open Shortcuts on your Mac and create a shortcut named exactly **Teum Focus**. Review any existing shortcut with that name before using the button.
2. Use **Shortcut Input** as the input variable. Stop the shortcut if no input is supplied.
3. Use **Adjust Date** to add the input number of **minutes** to the current date.
4. Use **Set Focus** to turn Do Not Disturb **on** until the adjusted date. Avoid the toggle action, which can switch off an active mode.
5. Finish with **Nothing** to avoid returning output.

This command only checks the shortcut’s name. It does not activate Focus.

```sh
shortcuts list | grep -Fx 'Teum Focus'
```

## Behavior

Clicking **Turn On for 45 min** launches the local shortcut with a number of minutes on standard input. The duration follows **Move Reminder**. No app names, tasks or notifications are passed. macOS may request approval the first time.

The end time is relative to the click. Pausing the timer or starting a break does not change it. Use Control Center to end Do Not Disturb early. Teum suppresses further suggestions until the scheduled end or the end of its normal cooldown, whichever comes later.

If the shortcut fails, check its name, input variable, units and end date in Shortcuts. A successful exit does not independently confirm the system’s Focus state.
