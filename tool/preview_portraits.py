from concurrent.futures import ThreadPoolExecutor
from io import BytesIO
from urllib.request import urlopen
from PIL import Image

photos = ['1534528741775-53994a69daeb','1500648767791-00dcc994a43e','1531123897727-8f129e1688ce','1535713875002-d1d0cf377fde','1506794778202-cad84cf45f1d','1524504388940-b1c1722653e1','1527980965255-d3b416303d12','1544005313-94ddf0286df2','1502823403499-6ccfcf4fb453']
def load(pair):
    i, photo=pair
    try:
        url=f'https://images.unsplash.com/photo-{photo}?w=600&q=80'
        image=Image.open(BytesIO(urlopen(url,timeout=10).read())).convert('RGB')
        image.thumbnail((600,1200))
        image.save(f'build/demo{i}.jpg',quality=92)
    except Exception as e:
        print(i,e)
with ThreadPoolExecutor(max_workers=5) as pool:
    list(pool.map(load,enumerate(photos)))
