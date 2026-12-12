// Direct upload of a file to a signed upload URL issued by the supermama-crm function (private video bucket or the
// public media bucket). XHR instead of fetch so the CRM can show progress for large lesson videos.

export interface UploadOptions {
  apikey: string;
  onProgress?: (fraction: number) => void;
  signal?: AbortSignal;
  /** Injected in tests. */
  xhr?: () => XMLHttpRequest;
}

export function uploadToSignedUrl(signedUrl: string, file: Blob, contentType: string, options: UploadOptions): Promise<void> {
  if (!/^https:\/\//.test(signedUrl)) return Promise.reject(new Error('UPLOAD_URL_INVALID'));
  return new Promise((resolve, reject) => {
    const request = (options.xhr ?? (() => new XMLHttpRequest()))();
    request.open('PUT', signedUrl);
    request.setRequestHeader('content-type', contentType);
    request.setRequestHeader('x-upsert', 'false');
    request.setRequestHeader('cache-control', 'max-age=3600');
    request.setRequestHeader('apikey', options.apikey);
    request.upload.onprogress = (event) => { if (event.lengthComputable) options.onProgress?.(event.loaded / event.total); };
    request.onload = () => (request.status >= 200 && request.status < 300 ? resolve() : reject(new Error(`UPLOAD_HTTP_${request.status}`)));
    request.onerror = () => reject(new Error('UPLOAD_NETWORK'));
    request.onabort = () => reject(new Error('UPLOAD_ABORTED'));
    options.signal?.addEventListener('abort', () => request.abort(), { once: true });
    request.send(file);
  });
}

export const VIDEO_TYPES: Record<string, string> = { mp4: 'video/mp4', m4v: 'video/x-m4v', webm: 'video/webm', mov: 'video/quicktime' };
export const IMAGE_TYPES: Record<string, string> = { jpg: 'image/jpeg', jpeg: 'image/jpeg', png: 'image/png', webp: 'image/webp' };

export function fileExt(name: string): string {
  const match = /\.([a-z0-9]{2,5})$/i.exec(name);
  return match ? match[1].toLowerCase() : '';
}

/** Reads the duration of a local video file (seconds) before upload; null when the browser cannot tell. */
export function videoDuration(file: File): Promise<number | null> {
  return new Promise((resolve) => {
    try {
      const url = URL.createObjectURL(file);
      const video = document.createElement('video');
      video.preload = 'metadata';
      video.onloadedmetadata = () => { URL.revokeObjectURL(url); resolve(Number.isFinite(video.duration) ? Math.round(video.duration) : null); };
      video.onerror = () => { URL.revokeObjectURL(url); resolve(null); };
      video.src = url;
    } catch { resolve(null); }
  });
}
