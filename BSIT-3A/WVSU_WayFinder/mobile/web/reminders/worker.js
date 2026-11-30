self.addEventListener('notificationclick', event => {
  event.notification.close();
  const schedule = new URL('../#/schedule', self.location.href);
  event.waitUntil(clients.openWindow(schedule.href));
});
