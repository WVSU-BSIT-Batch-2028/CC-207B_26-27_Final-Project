window.wayfinderReminders = {
  get supported() {
    return window.isSecureContext && 'Notification' in window;
  },
  get granted() {
    return this.supported && Notification.permission === 'granted';
  },
  async request() {
    return this.supported && await Notification.requestPermission() === 'granted';
  },
  async show(title, body, tag) {
    if (!this.granted) return;
    const options = {body, tag, icon: new URL('icons/Icon-192.png', document.baseURI).href};
    if ('serviceWorker' in navigator) {
      const registration = await navigator.serviceWorker.register(new URL('reminders/worker.js', document.baseURI));
      const worker = registration.installing || registration.waiting;
      if (!registration.active && worker) {
        await new Promise((resolve, reject) => {
          const check = () => {
            if (worker.state === 'activated') resolve();
            if (worker.state === 'redundant') reject(new Error('Notification worker unavailable'));
          };
          worker.addEventListener('statechange', check);
          check();
        });
      }
      await registration.showNotification(title, options);
    } else {
      new Notification(title, options);
    }
  }
};
