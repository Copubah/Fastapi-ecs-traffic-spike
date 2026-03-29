import http from "k6/http";
import { check, sleep } from "k6";

// Replace with your ALB DNS from terraform output
const ALB_URL = __ENV.ALB_URL || "http://your-alb-dns-here";

export const options = {
  stages: [
    { duration: "30s", target: 20 },   // ramp up to 20 users
    { duration: "1m",  target: 100 },  // spike to 100 users — triggers scale-out
    { duration: "2m",  target: 100 },  // hold at 100 — observe scaling
    { duration: "1m",  target: 20 },   // ramp down
    { duration: "2m",  target: 0 },    // cool down — observe scale-in
  ],
  thresholds: {
    http_req_duration: ["p(95)<500"],  // 95% of requests under 500ms
    http_req_failed:   ["rate<0.01"],  // less than 1% errors
  },
};

export default function () {
  const res = http.get(`${ALB_URL}/`);
  check(res, {
    "status is 200":        (r) => r.status === 200,
    "response has status":  (r) => JSON.parse(r.body).status === "ok",
    "response time < 500ms":(r) => r.timings.duration < 500,
  });
  sleep(0.5);
}
