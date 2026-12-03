// ΛΘ Chapter: service worker. Only job: show notifications and open the site when tapped.
self.addEventListener('install', function(){ self.skipWaiting(); });
self.addEventListener('activate', function(e){ e.waitUntil(self.clients.claim()); });
self.addEventListener('push', function(e){
  var d={}; try{ d=e.data?e.data.json():{} }catch(x){}
  e.waitUntil(self.registration.showNotification(d.title||'ΛΘ Chapter',{
    body:d.body||'', tag:d.tag||'lt', renotify:true, icon:'images/sigma-chi-crest.png', badge:'images/sigma-chi-crest.png', data:{url:d.url||'./'} })); });
self.addEventListener('notificationclick', function(e){
  e.notification.close();
  e.waitUntil(self.clients.matchAll({type:'window',includeUncontrolled:true}).then(function(list){
    for(var i=0;i<list.length;i++){ if('focus' in list[i]) return list[i].focus(); }
    return self.clients.openWindow((e.notification.data&&e.notification.data.url)||'./'); })); });
