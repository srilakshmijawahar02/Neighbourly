const {onDocumentCreated} = require("firebase-functions/v2/firestore");
const admin = require("firebase-admin");
admin.initializeApp();

/**
 * Sends multicast notifications with backward compatibility across
 * firebase-admin SDK versions.
 * @param {object} message Multicast message payload.
 * @return {Promise<object>} Send response summary.
 */
async function sendMulticastCompat(message) {
  const messaging = admin.messaging();

  if (typeof messaging.sendEachForMulticast === "function") {
    return messaging.sendEachForMulticast(message);
  }

  // Fallback for older SDKs without multicast helpers.
  const tokens = message.tokens || [];
  const results = await Promise.all(
      tokens.map((token) => {
        const singleMessage = {
          ...message,
          token,
        };
        delete singleMessage.tokens;
        return messaging.send(singleMessage)
            .then((messageId) => ({success: true, messageId}))
            .catch((error) => ({success: false, error}));
      }),
  );

  return {
    successCount: results.filter((r) => r.success).length,
    failureCount: results.filter((r) => !r.success).length,
    responses: results,
  };
}

exports.sendChatNotification = onDocumentCreated(
    "chats/{chatId}/messages/{messageId}",
    async (event) => {
      const snap = event.data;
      if (!snap) return null;
      const msg = snap.data();
      const chatId = event.params.chatId;

      // Get chat doc to find the other participant
      const chatDoc = await admin.firestore()
          .collection("chats").doc(chatId).get();
      const chat = chatDoc.data();
      if (!chat) return null;

      const senderId = msg.senderId;
      const recipientUid = chat.participants
          .find((uid) => uid !== senderId);
      if (!recipientUid) return null;

      // Get recipient's FCM token
      const userDoc = await admin.firestore()
          .collection("users").doc(recipientUid).get();
      const token = userDoc.data()?.fcmToken;
      if (!token) return null;

      const senderName =
          chat.participantNames?.[senderId] ?? "Someone";

      return admin.messaging().send({
        token,
        notification: {
          title: senderName,
          body: msg.text,
        },
        android: {priority: "high"},
      });
    },
);

// UNIFIED notification handler - handles all notification types
exports.handleAllNotifications = onDocumentCreated(
    "notifications/{notificationId}",
    async (event) => {
      const snap = event.data;
      if (!snap) return null;
      const notification = snap.data();
      const notificationType = notification.type;

      console.log(`Processing notification type: ${notificationType}`);

      try {
        // EMERGENCY ALERT - send to multiple recipients
        if (notificationType === "emergency_alert") {
          const recipients = notification.recipients || [];
          const requesterName = notification.requesterName;
          const alertId = notification.alertId;

          if (!recipients.length) {
            console.log("No recipients for emergency alert");
            return null;
          }

          // Get FCM tokens for all recipients
          const tokens = [];
          const tokenOwners = [];
          for (const recipientUid of recipients) {
            try {
              const userDoc = await admin.firestore()
                  .collection("users").doc(recipientUid).get();
              const token = userDoc.data()?.fcmToken;
              if (token) {
                tokens.push(token);
                tokenOwners.push({uid: recipientUid, token});
                console.log(`Added FCM token for ${recipientUid}`);
              } else {
                console.log(`No FCM token for ${recipientUid}`);
              }
            } catch (err) {
              const msg = `Error fetching token for ${recipientUid}`;
              console.error(msg, err);
            }
          }

          if (!tokens.length) {
            console.log("No valid FCM tokens found");
            await snap.ref.update({
              status: "failed",
              error: "No FCM tokens available",
            });
            return null;
          }

          const msg = `Sending emergency alert to ${tokens.length} devices`;
          console.log(msg);

          // Send multicast notification
          const response = await sendMulticastCompat({
            tokens,
            notification: {
              title: "ðŸš¨ Emergency Alert!",
              body: `${requesterName} needs help nearby!`,
            },
            data: {
              alertId: alertId,
              type: "emergency_alert",
            },
            android: {
              priority: "high",
              ttl: 300000,
            },
            webpush: {
              headers: {
                TTL: "300",
              },
            },
            apns: {
              headers: {
                "apns-priority": "10",
              },
              payload: {
                aps: {
                  "content-available": 1,
                  "sound": "default",
                  "badge": 1,
                },
              },
            },
          });

          const successMsg =
              `Emergency alert sent - Success: ${response.successCount}`;
          console.log(`${successMsg}, Failed: ${response.failureCount}`);

          const failureDetails = (response.responses || [])
              .map((r, i) => {
                if (r.success) return null;
                const errCode = r.error?.code || "unknown";
                const errMsg = r.error?.message || "unknown";
                const owner = tokenOwners[i];
                return {
                  index: i,
                  uid: owner?.uid || null,
                  code: errCode,
                  message: errMsg,
                };
              })
              .filter(Boolean);

          if (failureDetails.length) {
            console.error("Emergency alert failure details:", failureDetails);

            // Remove invalid tokens so future notifications can recover.
            const cleanupOps = failureDetails
                .filter((f) => {
                  const unregistered =
                    f.code === "messaging/registration-token-not-registered";
                  const invalid =
                    f.code === "messaging/invalid-registration-token";
                  return unregistered || invalid;
                })
                .map((f) => {
                  if (!f.uid) return null;
                  return admin.firestore()
                      .collection("users")
                      .doc(f.uid)
                      .set(
                          {fcmToken: admin.firestore.FieldValue.delete()},
                          {merge: true},
                      );
                })
                .filter(Boolean);

            if (cleanupOps.length) {
              await Promise.all(cleanupOps);
            }
          }

          // Update notification status
          await snap.ref.update({
            status: "sent",
            sentAt: admin.firestore.FieldValue.serverTimestamp(),
            successCount: response.successCount,
            failureCount: response.failureCount,
            failureDetails,
          });

          return response;
        }

        // SERVICE REQUEST or LOST ITEM
        if (notificationType === "service_request" ||
            notificationType === "lost_item") {
          const recipients = notification.recipients || [];
          const title = notification.title;
          const body = notification.body;

          if (!recipients.length) {
            console.log(`No recipients for ${notificationType}`);
            return null;
          }

          // Get FCM tokens for all recipients
          const tokens = [];
          const tokenOwners = [];
          for (const recipientUid of recipients) {
            try {
              const userDoc = await admin.firestore()
                  .collection("users").doc(recipientUid).get();
              const token = userDoc.data()?.fcmToken;
              if (token) {
                tokens.push(token);
                tokenOwners.push({uid: recipientUid, token});
              }
            } catch (err) {
              const msg = `Error fetching token for ${recipientUid}`;
              console.error(msg, err);
            }
          }

          if (!tokens.length) {
            console.log("No valid FCM tokens found");
            return null;
          }

          const sendMsg =
              `Sending ${notificationType} to ${tokens.length} devices`;
          console.log(sendMsg);

          // Send multicast notification
          const response = await sendMulticastCompat({
            tokens,
            notification: {
              title: title,
              body: body,
            },
            data: {
              type: notificationType,
              requestId: notification.requestId || "",
              itemId: notification.itemId || "",
              requesterUid: notification.requesterUid,
            },
            android: {
              priority: "high",
              ttl: 300000,
            },
            webpush: {
              headers: {
                TTL: "300",
              },
            },
            apns: {
              headers: {
                "apns-priority": "10",
              },
              payload: {
                aps: {
                  "content-available": 1,
                },
              },
            },
          });

          const successMsg =
              `${notificationType} sent - Success: ${response.successCount}`;
          console.log(`${successMsg}, Failed: ${response.failureCount}`);

          const failureDetails = (response.responses || [])
              .map((r, i) => {
                if (r.success) return null;
                const errCode = r.error?.code || "unknown";
                const errMsg = r.error?.message || "unknown";
                const owner = tokenOwners[i];
                return {
                  index: i,
                  uid: owner?.uid || null,
                  code: errCode,
                  message: errMsg,
                };
              })
              .filter(Boolean);

          if (failureDetails.length) {
            const failMsg = `${notificationType} failure details:`;
            console.error(failMsg, failureDetails);

            const cleanupOps = failureDetails
                .filter((f) => {
                  const unregistered =
                    f.code === "messaging/registration-token-not-registered";
                  const invalid =
                    f.code === "messaging/invalid-registration-token";
                  return unregistered || invalid;
                })
                .map((f) => {
                  if (!f.uid) return null;
                  return admin.firestore()
                      .collection("users")
                      .doc(f.uid)
                      .set(
                          {fcmToken: admin.firestore.FieldValue.delete()},
                          {merge: true},
                      );
                })
                .filter(Boolean);

            if (cleanupOps.length) {
              await Promise.all(cleanupOps);
            }
          }

          // Update notification status
          await snap.ref.update({
            status: "sent",
            sentAt: admin.firestore.FieldValue.serverTimestamp(),
            successCount: response.successCount,
            failureCount: response.failureCount,
            failureDetails,
          });

          return response;
        }

        // EMERGENCY MESSAGE - send to single recipient
        if (notificationType === "emergency_message") {
          const fcmToken = notification.fcmToken;
          const messageBody = notification.body;
          const alertId = notification.alertId;

          if (!fcmToken) {
            console.log("No FCM token for emergency message recipient");
            return null;
          }

          console.log("Sending emergency message notification");

          const response = await admin.messaging().send({
            token: fcmToken,
            notification: {
              title: notification.title,
              body: messageBody,
            },
            data: {
              alertId: alertId,
              type: "emergency_message",
              senderId: notification.senderId,
            },
            android: {
              priority: "high",
              ttl: 300000,
            },
            webpush: {
              headers: {
                TTL: "300",
              },
            },
            apns: {
              headers: {
                "apns-priority": "10",
              },
              payload: {
                aps: {
                  "content-available": 1,
                  "sound": "default",
                },
              },
            },
          });

          console.log("Emergency message sent successfully");

          // Update notification status
          await snap.ref.update({
            status: "sent",
            sentAt: admin.firestore.FieldValue.serverTimestamp(),
          });

          return response;
        }

        // RESPONDER ACCEPTED - send to single recipient
        if (notificationType === "responder_accepted") {
          const fcmToken = notification.fcmToken;
          if (!fcmToken) {
            console.log("No FCM token for responder_accepted recipient");
            return null;
          }

          console.log("Sending responder_accepted notification");

          const response = await admin.messaging().send({
            token: fcmToken,
            notification: {
              title: notification.title,
              body: notification.body,
            },
            data: {
              alertId: notification.alertId,
              type: "responder_accepted",
              responderUid: notification.responderUid,
            },
            android: {
              priority: "high",
              ttl: 300000,
            },
            webpush: {
              headers: {
                TTL: "300",
              },
            },
            apns: {
              headers: {
                "apns-priority": "10",
              },
              payload: {
                aps: {
                  "content-available": 1,
                  "sound": "default",
                },
              },
            },
          });

          console.log("Responder_accepted notification sent");

          await snap.ref.update({
            status: "sent",
            sentAt: admin.firestore.FieldValue.serverTimestamp(),
          });

          return response;
        }

        console.log(`Unknown notification type: ${notificationType}`);
        return null;
      } catch (error) {
        const msg = `Error processing ${notificationType} notification:`;
        console.error(msg, error);
        await snap.ref.update({
          status: "failed",
          error: error.message,
          failedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        return null;
      }
    },
);
