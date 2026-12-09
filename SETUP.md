# My Attendance Tracker — คู่มือติดตั้งออนไลน์

เว็บไซต์นี้เป็น PWA ธีมชมพูพาสเทล รองรับ iPhone ใช้ Firebase Authentication สำหรับล็อกอิน และ Firestore สำหรับซิงก์ข้อมูลข้ามอุปกรณ์ จำกัดการขาดไม่เกิน 3 ครั้งต่อวิชา

> GitHub Pages ให้บริการเฉพาะหน้าเว็บ การล็อกอินและเก็บข้อมูลออนไลน์จะเริ่มทำงานหลังตั้งค่า Firebase ตามขั้นตอนด้านล่าง

## สิ่งที่ต้องมี
- บัญชี Google สำหรับสร้าง Firebase project (มีแผนฟรีให้เริ่มต้น)
- บัญชีโฮสต์เว็บแบบ static เช่น Netlify, Cloudflare Pages หรือ GitHub Pages
- ไฟล์ในโฟลเดอร์นี้

## ขั้นตอนที่ 1: สร้าง Firebase project
1. เปิด [Firebase Console](https://console.firebase.google.com/) แล้วสร้าง project
2. ใน Project Overview กด Add app แล้วเลือก Web (`</>`)
3. เปิด Project settings → Your apps แล้วจด `apiKey`, `authDomain`, `projectId` และ `appId`

## ขั้นตอนที่ 2: เปิดล็อกอินและฐานข้อมูล
1. ไปที่ Build → Authentication → Get started → Sign-in method แล้วเปิด Email/Password
2. ใน Authentication → Settings → Authorized domains เพิ่ม `gaafiw.github.io`
3. ไปที่ Build → Firestore Database → Create database แล้วเลือก Production mode
4. เปิดแท็บ Rules คัดลอกเนื้อหาจาก `firestore.rules` วางแทน rules เดิม แล้วกด Publish

## ขั้นตอนที่ 3: ตั้งค่าเว็บ
1. เปิด `config.js` แล้วแทนค่า `YOUR_FIREBASE_API_KEY`, `YOUR_FIREBASE_PROJECT_ID` และ `YOUR_FIREBASE_APP_ID` ด้วยค่าจาก Firebase; `authDomain` ใช้รูปแบบ `YOUR_PROJECT_ID.firebaseapp.com`
2. บันทึกและ push `config.js` ขึ้น GitHub; GitHub Actions จะ deploy เว็บให้อัตโนมัติ
3. Firebase web config เป็นค่าฝั่ง client; ความเป็นส่วนตัวของข้อมูลบังคับด้วย Authentication และ `firestore.rules` อย่าใส่ service account key ในเว็บ

## ขั้นตอนที่ 4: สร้างบัญชีและติดตั้ง
1. เปิด URL เว็บไซต์ด้วย Safari หรือ Chrome
2. สมัครด้วยอีเมลและรหัสผ่าน แล้วเข้าสู่ระบบด้วยบัญชีเดียวกันบนอุปกรณ์อื่น
3. บน iPhone กด Share → Add to Home Screen หากต้องการติดตั้งเป็นแอป

## การใช้หลายอุปกรณ์
ล็อกอินด้วยบัญชีเดียวกันบนแต่ละอุปกรณ์ ข้อมูลรายวิชาจะถูกแยกตามบัญชีและซิงก์ผ่าน Firestore

## การสำรองข้อมูล
ในหน้าเว็บมีปุ่ม “ดาวน์โหลดข้อมูลสำรอง” เพื่อเก็บไฟล์ JSON ไว้ใน iCloud Drive หรือ Files เป็นระยะ และมีปุ่มนำเข้าเพื่อกู้คืน/เพิ่มข้อมูลจากไฟล์สำรอง
แนะนำให้ดาวน์โหลดไฟล์สำรองเป็นประจำ แม้จะมีฐานข้อมูลออนไลน์แล้วก็ตาม

## ข้อจำกัดที่ควรรู้
- เว็บไซต์ต้องเชื่อมอินเทอร์เน็ตเพื่อโหลด/บันทึก/ซิงก์ข้อมูล
- แต่ละบัญชีเห็นเฉพาะรายวิชาของตัวเองตาม Firestore security rules
- ระบบเตือนในหน้าเว็บเมื่อขาด 2 ครั้ง และปิดการบันทึกเมื่อครบ 3 ครั้ง ไม่ใช่การแจ้งเตือนแบบ push
- PWA นี้ยังไม่ทำ offline editing หรือ push notification
- การสำรอง JSON เป็นการสำรองที่ผู้ใช้กดเอง ไม่ใช่ backup อัตโนมัติของฐานข้อมูล
- แผนฟรีของผู้ให้บริการอาจมีข้อจำกัดหรือเงื่อนไขพักโปรเจกต์ ควรตรวจสอบเงื่อนไขปัจจุบันของผู้ให้บริการ
- อย่าเก็บข้อมูลลับหรือข้อมูลส่วนบุคคลของผู้อื่นในระบบนี้
