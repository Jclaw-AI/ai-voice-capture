import axios from 'axios'

const client = axios.create({
  baseURL: '',
  timeout: 30000,
})

// Request interceptor: add Authorization header
client.interceptors.request.use(
  (config) => {
    const token = localStorage.getItem('ihc_token')
    if (token) {
      config.headers['Authorization'] = `Bearer ${token}`
    }
    return config
  },
  (error) => Promise.reject(error)
)

// Response interceptor: handle 401
client.interceptors.response.use(
  (response) => response,
  (error) => {
    if (error.response && error.response.status === 401) {
      localStorage.removeItem('ihc_token')
      localStorage.removeItem('ihc_user')
      window.location.href = '/admin/login'
    }
    return Promise.reject(error)
  }
)

export default client
