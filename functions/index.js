const {onSchedule} = require('firebase-functions/v2/scheduler');
const {onRequest} = require('firebase-functions/v2/https');
const admin = require('firebase-admin');

admin.initializeApp();

/**
 * 매 시간마다 실행되어 해당 시간에 알림이 설정된 사용자에게 FCM 푸시 전송
 * Cloud Scheduler에서 매 시간 정각에 호출
 */
exports.sendDailyBibleNotifications = onSchedule(
  {
    schedule: '* * * * *', // 매 분마다 실행 (크론 표현식: 분 시 일 월 요일)
    timeZone: 'Asia/Seoul', // 한국 시간대
  },
  async (event) => {
    // 한국 시간대(Asia/Seoul)로 현재 시간 가져오기
    const now = new Date();
    const koreaTime = new Date(now.toLocaleString('en-US', { timeZone: 'Asia/Seoul' }));
    const currentHour = koreaTime.getHours();
    const currentMinute = koreaTime.getMinutes();

    try {
      // Firestore에서 현재 시간에 알림이 설정된 사용자 조회
      const db = admin.firestore();
      const notificationsRef = db.collection('user_notifications');
      
      // enabled가 true이고, hour와 minute이 현재 시간과 일치하는 사용자 조회
      const snapshot = await notificationsRef
        .where('enabled', '==', true)
        .where('hour', '==', currentHour)
        .where('minute', '==', currentMinute)
        .get();

      if (snapshot.empty) {
        return null;
      }

      // 각 사용자에게 FCM 푸시 전송
      const promises = [];
      snapshot.forEach((doc) => {
        const data = doc.data();
        const fcmToken = data.fcm_token;
        const userId = data.user_id || doc.id;

        if (!fcmToken || fcmToken.trim() === '') {
          return;
        }

        // 오늘 날짜를 YYYY-MM-DD 형식으로 가져오기
        const today = koreaTime.toISOString().split('T')[0]; // YYYY-MM-DD

        // 비동기로 성경 제목 가져오기
        const sendNotificationPromise = (async () => {
          let notificationBody = '성경 읽을 시간입니다. ^^';
          
          try {
            // bible_reading에서 오늘 날짜와 사용자 ID로 조회
            const bibleReadingRef = db.collection('bible_reading');
            const readingQuery = await bibleReadingRef
              .where('user_id', '==', userId)
              .where('bible_ymd', '==', today)
              .limit(1)
              .get();

            if (!readingQuery.empty) {
              const readingData = readingQuery.docs[0].data();
              const bibleId = readingData.bible_id || readingData.BIBLE_ID || readingData.bibleId;

              if (bibleId) {
                // bible_url에서 bible_id로 제목 조회
                let title = '';
                
                // 먼저 문서 ID로 조회 시도
                const bibleUrlDoc = await db.collection('bible_url').doc(bibleId).get();
                
                if (bibleUrlDoc.exists) {
                  const urlData = bibleUrlDoc.data();
                  title = urlData.title || urlData.TITLE || urlData.Title || '';
                } else {
                  // 문서 ID로 찾지 못한 경우, 필드로 조회
                  const urlQuery = await db.collection('bible_url')
                    .where('bible_id', '==', bibleId)
                    .limit(1)
                    .get();
                  
                  if (urlQuery.empty) {
                    // 대소문자 다른 경우 시도
                    const urlQuery2 = await db.collection('bible_url')
                      .where('BIBLE_ID', '==', bibleId)
                      .limit(1)
                      .get();
                    
                    if (!urlQuery2.empty) {
                      const urlData = urlQuery2.docs[0].data();
                      title = urlData.title || urlData.TITLE || urlData.Title || '';
                    }
                  } else {
                    const urlData = urlQuery.docs[0].data();
                    title = urlData.title || urlData.TITLE || urlData.Title || '';
                  }
                }
                
                if (title) {
                  notificationBody = `오늘 읽을 말씀은 ${title} 입니다.`;
                }
              }
            }
          } catch (error) {
            // 에러 발생 시 기본 메시지 사용
          }

          const message = {
            notification: {
              title: '성경 읽기 알림',
              body: notificationBody,
            },
            data: {
              type: 'daily_bible_reading',
              timestamp: now.toISOString(),
            },
            token: fcmToken,
            android: {
              priority: 'high',
              notification: {
                channelId: 'daily_bible_reading',
                sound: 'default',
                priority: 'high',
              },
            },
            apns: {
              payload: {
                aps: {
                  sound: 'default',
                  badge: 1,
                },
              },
            },
          };

          return admin
            .messaging()
            .send(message)
            .then((response) => {
              return response;
            })
            .catch((error) => {
              // FCM 토큰이 유효하지 않은 경우 (예: 앱 삭제, 토큰 만료)
              if (error.code === 'messaging/invalid-registration-token' ||
                  error.code === 'messaging/registration-token-not-registered') {
                // Firestore에서 해당 사용자의 알림 설정 비활성화 또는 토큰 제거
                return notificationsRef.doc(doc.id).update({
                  enabled: false,
                  fcm_token: admin.firestore.FieldValue.delete(),
                });
              }
              throw error;
            });
        })();

        promises.push(sendNotificationPromise);
      });

      const results = await Promise.allSettled(promises);
      const successCount = results.filter((r) => r.status === 'fulfilled').length;
      const failureCount = results.filter((r) => r.status === 'rejected').length;

      return {
        success: true,
        total: snapshot.size,
        successCount,
        failureCount,
        timestamp: now.toISOString(),
      };
    } catch (error) {
      throw error;
    }
  }
);

/**
 * 수동으로 알림 전송 테스트용 함수 (HTTP 트리거)
 * 예: https://[region]-[project-id].cloudfunctions.net/testSendNotifications?hour=15&minute=13
 */
exports.testSendNotifications = onRequest(async (req, res) => {
  // 한국 시간대(Asia/Seoul)로 현재 시간 가져오기
  const now = new Date();
  const koreaTime = new Date(now.toLocaleString('en-US', { timeZone: 'Asia/Seoul' }));
  const hour = parseInt(req.query.hour) || koreaTime.getHours();
  const minute = parseInt(req.query.minute) || koreaTime.getMinutes();

  try {
    const db = admin.firestore();
    const notificationsRef = db.collection('user_notifications');
    
    const snapshot = await notificationsRef
      .where('enabled', '==', true)
      .where('hour', '==', hour)
      .where('minute', '==', minute)
      .get();

    if (snapshot.empty) {
      res.status(200).json({
        success: false,
        message: `시간 ${hour}:${minute}에 알림이 설정된 사용자가 없습니다.`,
        count: 0,
      });
      return;
    }

    const promises = [];
    snapshot.forEach((doc) => {
      const data = doc.data();
      const fcmToken = data.fcm_token;
      const userId = data.user_id || doc.id;

      if (!fcmToken || fcmToken.trim() === '') {
        return;
      }

      // 오늘 날짜를 YYYY-MM-DD 형식으로 가져오기
      const today = koreaTime.toISOString().split('T')[0]; // YYYY-MM-DD

      // 비동기로 성경 제목 가져오기
      const sendNotificationPromise = (async () => {
        let notificationBody = '성경 읽을 시간입니다. ^^';
        
        try {
          // bible_reading에서 오늘 날짜와 사용자 ID로 조회
          const bibleReadingRef = db.collection('bible_reading');
          const readingQuery = await bibleReadingRef
            .where('user_id', '==', userId)
            .where('bible_ymd', '==', today)
            .limit(1)
            .get();

          if (!readingQuery.empty) {
            const readingData = readingQuery.docs[0].data();
            const bibleId = readingData.bible_id || readingData.BIBLE_ID;

            if (bibleId) {
              // bible_url에서 bible_id로 제목 조회
              const bibleUrlDoc = await db.collection('bible_url').doc(bibleId).get();
              
              if (!bibleUrlDoc.exists) {
                // 문서 ID로 찾지 못한 경우, 필드로 조회
                const urlQuery = await db.collection('bible_url')
                  .where('bible_id', '==', bibleId)
                  .limit(1)
                  .get();
                
                if (!urlQuery.empty) {
                  const urlData = urlQuery.docs[0].data();
                  const title = urlData.title || urlData.TITLE || '';
                  if (title) {
                    notificationBody = `오늘 읽을 말씀은 ${title} 입니다.`;
                  }
                }
              } else {
                const urlData = bibleUrlDoc.data();
                const title = urlData.title || urlData.TITLE || '';
                if (title) {
                  notificationBody = `오늘 읽을 말씀은 ${title} 입니다.`;
                }
              }
            }
          }
        } catch (error) {
          // 에러 발생 시 기본 메시지 사용
        }

        const message = {
          notification: {
            title: '성경 읽기 알림 (테스트)',
            body: notificationBody,
          },
          data: {
            type: 'daily_bible_reading',
            timestamp: new Date().toISOString(),
          },
          token: fcmToken,
          android: {
            priority: 'high',
            notification: {
              channelId: 'daily_bible_reading',
              sound: 'default',
              priority: 'high',
            },
          },
        };

        return admin
          .messaging()
          .send(message)
          .then((response) => {
            return { userId, success: true };
          })
          .catch((error) => {
            return { userId, success: false, error: error.message };
          });
      })();

      promises.push(sendNotificationPromise);
    });

    const results = await Promise.allSettled(promises);
    const successCount = results.filter((r) => r.status === 'fulfilled' && r.value.success).length;
    const failureCount = results.length - successCount;

    res.status(200).json({
      success: true,
      message: `테스트 알림 전송 완료`,
      total: snapshot.size,
      successCount,
      failureCount,
      results: results.map((r) => (r.status === 'fulfilled' ? r.value : { success: false, error: r.reason })),
    });
  } catch (error) {
    res.status(500).json({
      success: false,
      error: error.message,
    });
  }
});

