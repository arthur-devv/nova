/* Receive idle/resume notifications only. Never receives keys, buttons or content. */
#include <stdio.h>
#include <stdint.h>
#include <string.h>
#include <wayland-client.h>
#include "idle-protocol.h"
static struct ext_idle_notifier_v1 *notifier;
static struct wl_seat *seat;
static void found(void *d,struct wl_registry *r,uint32_t id,const char *iface,uint32_t v) {
 if(!strcmp(iface,"ext_idle_notifier_v1") && v>=2) notifier=wl_registry_bind(r,id,&ext_idle_notifier_v1_interface,2);
 if(!strcmp(iface,"wl_seat")) seat=wl_registry_bind(r,id,&wl_seat_interface,1);
}
static void removed(void *d,struct wl_registry *r,uint32_t id) {}
static void idle(void *d,struct ext_idle_notification_v1 *n) {puts("idle");fflush(stdout);}
static void resumed(void *d,struct ext_idle_notification_v1 *n) {puts("active");fflush(stdout);}
int main(void) {
 struct wl_display *display=wl_display_connect(NULL);if(!display)return 2;
 struct wl_registry *registry=wl_display_get_registry(display);
 const struct wl_registry_listener listener={found,removed};wl_registry_add_listener(registry,&listener,NULL);
 if(wl_display_roundtrip(display)<0 || !notifier || !seat)return 3;
 struct ext_idle_notification_v1 *notification=ext_idle_notifier_v1_get_input_idle_notification(notifier,60000,seat);
 const struct ext_idle_notification_v1_listener events={idle,resumed};ext_idle_notification_v1_add_listener(notification,&events,NULL);
 /* Protocol starts active. The service holds 65 seconds before crediting,
    longer than this idle timeout; an initially idle seat earns nothing. */
 puts("active");fflush(stdout);
 while(wl_display_dispatch(display)!=-1){}return 4;
}
