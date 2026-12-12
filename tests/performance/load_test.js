import http from 'k6/http';
import { check } from 'k6';
import { Counter, Rate } from 'k6/metrics';

const BASE_URL = __ENV.BASE_URL || 'http://10.0.11.18';
const TARGET_RPS = Number(__ENV.RPS || 10);
const DURATION = __ENV.DURATION || '60s';

const PRE_VUS = Number(__ENV.PRE_VUS || 1000);
const MAX_VUS = Number(__ENV.MAX_VUS || 2000);

const app1Requests = new Counter('app1_requests');
const app2Requests = new Counter('app2_requests');

const cacheHits = new Counter('cache_hits');
const cacheMisses = new Counter('cache_misses');

const cacheHitRatio = new Rate('cache_hit_ratio');
const requestSuccess = new Rate('request_success');

export const options = {
    scenarios: {
        delivery_load_test: {
            executor: 'constant-arrival-rate',
            rate: TARGET_RPS,
            timeUnit: '1s',
            duration: DURATION,
            preAllocatedVUs: PRE_VUS,
            maxVUs: MAX_VUS,
            gracefulStop: '10s',
        },
    },

    thresholds: {
        http_req_duration: [
            'avg<=200',
            'p(95)<=500',
        ],

        http_req_failed: ['rate<=0.01'],
        request_success: ['rate>=0.99'],
        dropped_iterations: ['count==0'],
    },

    summaryTrendStats: [
        'avg',
        'min',
        'med',
        'max',
        'p(90)',
        'p(95)',
        'p(99)',
    ],
};

export default function () {
    const response = http.get(
        `${BASE_URL}/api/summary`,
        { timeout: '5s' }
    );

    let data = null;

    try {
        data = response.json();
    } catch (_) {
        // Invalid JSON response
    }

    const success = check(response, {
        'HTTP status is 200':
            (r) => r.status === 200,

        'valid summary response':
            () => data !== null &&
                  data.summary !== undefined,

        'valid backend server':
            () => data !== null &&
                  ['app1', 'app2'].includes(data.server),
    });

    requestSuccess.add(success);

    if (!success || data === null) {
        return;
    }

    if (data.server === 'app1') {
        app1Requests.add(1);
    }

    if (data.server === 'app2') {
        app2Requests.add(1);
    }

    if (data.cache === 'HIT') {
        cacheHits.add(1);
        cacheHitRatio.add(true);
    }

    if (data.cache === 'MISS') {
        cacheMisses.add(1);
        cacheHitRatio.add(false);
    }
}