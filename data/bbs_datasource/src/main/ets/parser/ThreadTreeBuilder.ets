import { PostFloor, ThreadLayoutMode } from '@pkubbs/common_core';

export interface DisplayFloorItem {
  floor: PostFloor;
  depth: number;
  parentFloorNumber: number;
  parentAuthor: string;
  parentSnippet: string;
}

const MAX_TREE_DEPTH: number = 3;
const MAX_SNIPPET_LEN: number = 80;

function makeSnippet(text: string): string {
  const flat: string = text.replace(/\s+/g, ' ').trim();
  if (flat.length <= MAX_SNIPPET_LEN) {
    return flat;
  }
  return `${flat.substring(0, MAX_SNIPPET_LEN)}...`;
}

export class ThreadTreeBuilder {
  static buildDisplayList(
    posts: PostFloor[],
    mode: ThreadLayoutMode,
    opOnly: boolean
  ): DisplayFloorItem[] {
    if (posts.length === 0) {
      return [];
    }
    const byPostId: Map<string, PostFloor> = new Map<string, PostFloor>();
    for (let i = 0; i < posts.length; i++) {
      const p: PostFloor = posts[i];
      if (p.postId.length > 0) {
        byPostId.set(p.postId, p);
      }
    }
    const rootId: string = posts[0].rootPostId.length > 0 ? posts[0].rootPostId : posts[0].postId;

    const getDirectParent = (floor: PostFloor): PostFloor | null => {
      const pid: string = floor.parentPostId;
      if (pid.length === 0 || pid === floor.postId || pid === rootId) {
        return null;
      }
      const parent: PostFloor | undefined = byPostId.get(pid);
      return parent !== undefined ? parent : null;
    };

    const toDisplayItem = (floor: PostFloor, depth: number): DisplayFloorItem => {
      const parent: PostFloor | null = getDirectParent(floor);
      if (parent === null) {
        return {
          floor: floor,
          depth: depth,
          parentFloorNumber: -1,
          parentAuthor: '',
          parentSnippet: ''
        };
      }
      return {
        floor: floor,
        depth: depth,
        parentFloorNumber: parent.floorNumber,
        parentAuthor: parent.author,
        parentSnippet: makeSnippet(parent.bodyText)
      };
    };

    if (mode === ThreadLayoutMode.FLAT || opOnly) {
      const flatOut: DisplayFloorItem[] = [];
      for (let i = 0; i < posts.length; i++) {
        const p: PostFloor = posts[i];
        if (opOnly && !p.isOp) {
          continue;
        }
        flatOut.push(toDisplayItem(p, 0));
      }
      return flatOut;
    }

    // Tree mode: group replies beneath their direct parent floor (cycle-safe DFS)
    const childrenByParent: Map<string, PostFloor[]> = new Map<string, PostFloor[]>();
    const topLevel: PostFloor[] = [];
    for (let i = 0; i < posts.length; i++) {
      const p: PostFloor = posts[i];
      const parent: PostFloor | null = getDirectParent(p);
      if (parent === null) {
        topLevel.push(p);
      } else {
        const existing: PostFloor[] | undefined = childrenByParent.get(parent.postId);
        if (existing !== undefined) {
          existing.push(p);
        } else {
          childrenByParent.set(parent.postId, [p]);
        }
      }
    }

    const out: DisplayFloorItem[] = [];
    const visited: Set<string> = new Set<string>();
    const emitSubtree = (node: PostFloor, depth: number): void => {
      if (visited.has(node.postId)) {
        return;
      }
      visited.add(node.postId);
      out.push(toDisplayItem(node, Math.min(depth, MAX_TREE_DEPTH)));
      const kids: PostFloor[] | undefined = childrenByParent.get(node.postId);
      if (kids !== undefined) {
        for (let i = 0; i < kids.length; i++) {
          emitSubtree(kids[i], depth + 1);
        }
      }
    };

    for (let i = 0; i < topLevel.length; i++) {
      emitSubtree(topLevel[i], 0);
    }
    // Emit any remaining nodes that formed a disconnected cycle
    for (let i = 0; i < posts.length; i++) {
      if (!visited.has(posts[i].postId)) {
        emitSubtree(posts[i], 0);
      }
    }
    return out;
  }
}
