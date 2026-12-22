export async function persistCoverImage<T>(options: {
  uploadedId: string;
  previousId: string | null;
  save: () => Promise<T>;
  invalidate: () => Promise<unknown>;
  remove: (publicId: string) => Promise<void>;
}): Promise<T> {
  const { uploadedId, previousId, save, invalidate, remove } = options;
  const updated = await save().catch(async (error: unknown) => {
    if (uploadedId !== previousId) await remove(uploadedId);
    throw error;
  });

  await invalidate();
  if (previousId && previousId !== uploadedId) await remove(previousId);
  return updated;
}
